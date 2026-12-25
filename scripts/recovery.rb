# frozen_string_literal: true
require_relative 'preflight'
require 'digest'
require 'fileutils'
require 'find'
require 'tmpdir'
require 'time'
require 'sqlite3'

module Recovery
  module_function
  ROOT = File.expand_path('..', __dir__)
  STORE = File.join(Dir.home, '.local/state/darwin-recovery')
  PROFILE = '/nix/var/nix/profiles/system'
  BREW = '/opt/homebrew/bin/brew'
  APPS = [
    '.orca', 'Library/Application Support/Orca', 'Library/Preferences/com.stablyai.orca.plist',
    '.claude', '.claude.json', '.codex/config.toml', '.codex/history.jsonl',
    '.codex/session_index.jsonl', '.codex/sessions', '.codex/archived_sessions',
    '.config/slack-agent-gateway/env', '.config/slack-copilot/env'
  ].freeze

  def capture(*args)
    Preflight.capture(*args)
  end

  def git(repo, *args)
    capture('git', '-C', repo, *args)
  end

  def state
    return {} unless File.symlink?(PROFILE)
    system = File.realpath(PROFILE)
    abort 'Active system differs from profile. Inspect before proceeding.' unless File.identical?(system, '/run/current-system')
    { 'generation' => File.readlink(PROFILE)[/system-(\d+)-link$/, 1],
      'system' => system, 'system_path' => File.realpath("#{system}/sw") }
  end

  def repositories
    [ROOT, File.expand_path('../personal-skills', ROOT)].select { |dir| File.directory?(dir) }
  end

  def versions
    repositories.to_h do |dir|
      [File.basename(dir), { 'commit' => git(dir, 'rev-parse', 'HEAD').strip,
                             'status' => git(dir, 'status', '--porcelain') }]
    end
  end

  def tree(dir)
    records = {}
    Find.find(dir) do |file|
      info = File.lstat(file)
      next if info.directory?
      name = file.delete_prefix(dir + '/')
      records[name] = if info.symlink?
                        ['link', File.readlink(file)]
                      elsif info.file?
                        [info.mode, Digest::SHA256.file(file).hexdigest]
                      else
                        abort "Unexpected special file: #{file}"
                      end
    end
    records
  end

  def verify(folder)
    json = File.binread("#{folder}/manifest.json")
    abort 'Manifest checksum mismatch' unless Digest::SHA256.hexdigest(json) == File.read("#{folder}/SHA256").strip
    data = JSON.parse(json)
    abort 'Backup contents differ from manifest' unless tree("#{folder}/data") == data.fetch('files')
    data
  end

  def copy(source, dest)
    FileUtils.mkdir_p(File.dirname(dest))
    capture('/bin/cp', '-cRp', source, dest)
    abort "Copy missing: #{source}" unless File.exist?(dest) || File.symlink?(dest)
  end

  # Use SQLite's online backup API for active session databases, including WAL data.
  def database(source, dest)
    FileUtils.mkdir_p(File.dirname(dest))
    SQLite3::Database.new(source, readonly: true) do |live|
      SQLite3::Database.new(dest) do |saved|
        backup = SQLite3::Backup.new(saved, 'main', live, 'main')
        begin
          result = backup.step(-1)
          abort "SQLite backup failed (#{result}): #{source}" unless result == SQLite3::Constants::ErrorCode::DONE
        ensure
          backup.finish
        end
        abort "Integrity check failed: #{source}" unless saved.execute('PRAGMA quick_check') == [['ok']]
      end
    end
  end

  def snapshot(kind)
    previous_mask = File.umask(0o077)
    ENV.update('HOMEBREW_NO_AUTO_UPDATE' => '1', 'HOMEBREW_NO_ANALYTICS' => '1')
    FileUtils.mkdir_p(STORE, mode: 0o700)
    abort 'Recovery directory cannot be a symlink' if File.symlink?(STORE)
    abort 'Recovery storage must be private' unless File.owned?(STORE) && (File.stat(STORE).mode & 0o077).zero?
    abort 'Less than 10 GiB free for recovery' if capture('/bin/df', '-k', STORE).lines.last.split[3].to_i < 10 * 1024 * 1024
    folder = Dir.mktmpdir('.pending-', STORE)
    root = "#{folder}/data"
    metadata = state.merge('time' => Time.now.utc.iso8601, 'repos' => versions, 'kind' => kind)
    repositories.each do |dir|
      git(dir, 'ls-files', '-co', '--exclude-standard', '-z').split("\0").uniq.each do |name|
        src = File.join(dir, name)
        next unless File.exist?(src) || File.symlink?(src)
        copy(src, "#{root}/repos/#{File.basename(dir)}/#{name}")
      end
    end
    if File.executable?(BREW)
      metadata['brew'] = capture(BREW, 'list', '--versions').lines
      metadata['taps'] = capture(BREW, 'tap').lines
    end
    metadata['services'] = capture(BREW, 'services', 'list').lines if File.executable?(BREW)
    metadata['environment'] = ENV.select { |key, _| %w[PATH JAVA_HOME EDITOR SHELL].include?(key) }
    metadata['tools'] = {}
    %w[git node python3 pnpm].each do |tool|
      exe = ENV.fetch('PATH').split(':').map { |d| File.join(d, tool) }.find { |f| File.executable?(f) }
      metadata['tools'][tool] = [File.realpath(exe), capture(exe, '--version').strip] if exe
    end
    if kind == 'baseline'
      save_baseline(root, metadata)
    end
    APPS.each do |name|
      src = File.join(Dir.home, name)
      copy(src, "#{root}/home/#{name}") if File.exist?(src)
    end
    settings = File.join(Dir.home, '.claude/settings.json')
    copy(File.realpath(settings), "#{root}/claude-settings.json") if File.file?(settings)
    patterns = ['.codex/{state,thread_history}_*.sqlite', 'Library/Application Support/Orca/{agent-session-domain,orchestration}.db',
                'Library/Application Support/Orca/profiles/*/profile-state.db']
    databases = patterns.flat_map { |pattern| Dir.glob(File.join(Dir.home, pattern)) }
    databases.each do |src|
      database(src, "#{root}/sqlite/#{src.delete_prefix(Dir.home + '/')}")
    end
    metadata['databases'] = databases.length
    abort 'Profile or repository changed during backup' unless metadata['repos'] == versions && state['system'] == metadata['system']
    metadata['files'] = tree(root)
    repositories.each do |dir|
      prefix = "repos/#{File.basename(dir)}/"
      metadata['files'].each do |name, record|
        next unless name.start_with?(prefix)
        live = File.join(dir, name.delete_prefix(prefix))
        value = record.first == 'link' ? File.readlink(live) : Digest::SHA256.file(live).hexdigest
        abort "Repository changed during backup: #{name}" unless value == record.last
      end
    end
    json = JSON.generate(metadata)
    File.write("#{folder}/manifest.json", json)
    File.write("#{folder}/SHA256", Digest::SHA256.hexdigest(json))
    verify(folder)
    final = File.join(STORE, "#{kind}-#{Time.now.utc.strftime('%Y%m%dT%H%M%SZ')}-#{File.basename(folder).split('-').last}")
    File.rename(folder, final)
    puts "Verified #{metadata['files'].size} files and #{databases.size} live databases: #{final}"
    final
  ensure
    File.umask(previous_mask)
    # Only remove the incomplete staging tree made by this invocation.
    FileUtils.remove_entry_secure(folder) if folder && File.directory?(folder)
  end

  def stage(folder)
    data = verify(folder)
    abort 'Expected a recovery baseline' unless data['kind'] == 'baseline'
    dest = Dir.mktmpdir('review-', STORE)
    source = File.join(folder, 'data/repos')
    copy(source, File.join(dest, 'repos'))
    abort 'Restored source mismatch' unless tree(source) == tree(File.join(dest, 'repos'))
    puts "Review restored sources in #{dest}/repos"
    puts 'No live files changed. Review diffs and rerun preflight before any switch.'
  end

  def save_baseline(root, metadata)
    Preflight.run
    query = 'c: { inherit (c.homebrew) brewfile; system = c.system.path.outPath; home = c.home-manager.users.${c.system.primaryUser}.home.path.outPath; }'
    plan = JSON.parse(capture('nix', 'eval', '--no-write-lock-file', '--json', '.#darwinConfigurations.mac.config', '--apply', query))
    user_path = "/etc/profiles/per-user/#{ENV.fetch('USER')}"
    refs = capture('nix-store', '-q', '--references', File.realpath(user_path)).lines.map(&:strip)
    abort 'Baseline changes active tool paths' unless metadata['system_path'] == plan['system'] && refs.include?(plan['home'])
    metadata['home_path'] = plan['home']
    File.write("#{root}/Brewfile", plan['brewfile'])
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV
  when ['backup'], ['baseline']
    Recovery.snapshot(ARGV.first)
  else
    abort 'Use backup, baseline, stage DIRECTORY or verify DIRECTORY' unless ARGV.length == 2 && %w[stage verify].include?(ARGV.first)
    if ARGV.first == 'stage'
      Recovery.stage(ARGV.last)
      exit
    end
    data = Recovery.verify(ARGV.last)
    puts "Verified #{data['kind']} for generation #{data['generation']} at #{data['time']}"
  end
end
