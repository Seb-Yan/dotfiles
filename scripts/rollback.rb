# frozen_string_literal: true
require_relative 'recovery'

module Rollback
  module_function

  def generation(number)
    abort 'Expected a positive generation number' unless number.match?(/\A[1-9][0-9]*\z/)
    path = "#{Recovery::PROFILE}-#{number}-link"
    abort "Missing generation #{number}" unless File.symlink?(path) && File.directory?(path)
    target = File.realpath(path)
    abort 'Unexpected system profile' unless target.start_with?('/nix/store/') &&
      File.read("#{target}/systemConfig").strip == target && File.executable?("#{target}/activate")
    target
  end

  def bundle(activation)
    commands = activation.lines.select { |line| line.include?('brew bundle ') }
    abort 'Unknown Homebrew activation layout' unless commands.length == 1
    line = commands.first.strip
    match = line.match(%r{\A(HOMEBREW_NO_AUTO_UPDATE=1 )?brew bundle --file='(/nix/store/[a-z0-9]+-Brewfile)' --no-upgrade --zap --force-cleanup --force\z})
    abort 'Unrecognized Homebrew flags. Refusing activation.' unless match
    [match[2], !match[1].nil?]
  end

  def check(number)
    target = generation(number)
    puts "Inspecting generation #{number}: #{target}"
    activation = File.read("#{target}/activate")
    file, pinned = bundle(activation)
    brewfile = File.read(file)
    brewfile.each_line do |line|
      next if line.strip.empty? || line.start_with?('#')
      abort 'Refusing executable or unexpected Brewfile directives' unless line.strip.match?(%r{\A(?:tap|cask|brew) "[a-zA-Z0-9@+_./-]+"(?:, trusted: true)?\z})
    end
    risks = Preflight.brew_risks(brewfile)
    risks << 'Target permits automatic Homebrew updates' unless pinned
    risks << 'Claude or Orca protection missing' unless ['claude-code@latest', 'stablyai/orca/orca'].all? { |name| brewfile.include?("cask \"#{name}\"") }
    risks << 'Orca tap missing' unless brewfile.include?('tap "stablyai/orca"')

    handler = activation[%r{/nix/store/[a-z0-9]+-activation-#{Regexp.escape(Preflight.capture('id', '-un').strip)}(?=\s|$)}]
    abort 'No matching Home Manager activation' unless handler
    hm = File.read(handler)[%r{/nix/store/[a-z0-9]+-home-manager-generation(?=/activate)}]
    abort 'No matching Home Manager generation' unless hm
    files = File.realpath("#{hm}/home-files")
    names = []
    Find.find(files) do |path|
      next if File.lstat(path).directory?
      name = path.delete_prefix(files + '/')
      names << name
      risks << "Unavailable source: #{name}" unless File.exist?(path)
    end
    risks.concat(Preflight.collisions(Dir.home, names).compact)
    risks << 'Legacy MCP removal detected' if File.read("#{hm}/activate").include?('mcp remove')
    puts "Target software: #{File.realpath("#{target}/sw")}, #{File.realpath("#{hm}/home-path")}"
    puts "Current checkout: #{Recovery.versions.fetch('dotfiles').fetch('commit')}"
    abort "Rollback blocked:\n#{risks.join("\n")}" unless risks.empty?
    target
  end

  def run(args)
    mode, number = args
    abort 'Usage: rollback.sh [--check [GENERATION] | --apply GENERATION]' unless args.size <= 2 && [nil, '--check', '--apply'].include?(mode)
    state = Recovery.state
    current = Integer(state.fetch('generation'))
    if mode == '--apply'
      abort 'Explicit generation required' unless number
    end
    previous = Dir.glob("#{Recovery::PROFILE}-*-link").map { |p| p[/system-(\d+)-link$/, 1] }.compact.map(&:to_i)
    number ||= previous.select { |n| n < current }.max.to_s
    target = check(number)
    abort 'Target is not an earlier generation' unless number.to_i < current
    saved = Dir.glob("#{Recovery::STORE}/{baseline,backup}-*/manifest.json").sort.reverse.find do |file|
      JSON.parse(File.read(file))['system'] == target
    end
    abort 'No verified recovery point for this target. Use a reviewed baseline.' unless saved
    data = Recovery.verify(File.dirname(saved))
    repos = Recovery.versions
    data['repos'].each do |name, repo|
      puts "#{name}: saved #{repo['commit']}, current #{repos.dig(name, 'commit')}"
    end
    abort 'Uncommitted dotfiles changes. Preserve and review before rollback.' unless repos.fetch('dotfiles')['status'].empty?
    abort 'Missing or different ~/.dotfiles checkout' unless File.identical?(Recovery::ROOT, File.join(Dir.home, '.dotfiles'))
    puts 'Target passed. Live out-of-store files and application data will not rewind.'
    return unless mode == '--apply'

    Recovery.snapshot('backup')
    abort 'State changed during backup' unless Recovery.state == state && Recovery.versions == repos && check(number) == target
    exec('sudo', '/run/current-system/sw/bin/darwin-rebuild', '--switch-generation', number)
  end
end

Rollback.run(ARGV) if $PROGRAM_NAME == __FILE__
