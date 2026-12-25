# frozen_string_literal: true
require 'json'
require 'open3'
require 'tempfile'

module Preflight
  module_function

  def capture(*args)
    out, err, status = Open3.capture3(*args)
    abort "#{args.first} failed: #{err}#{out}" unless status.success?
    out
  end

  # Allow only download-cache eviction. Unknown cleanup output must stop a switch.
  def cleanup_risks(output, cache)
    output.lines.map(&:strip).reject do |line|
      line.empty? || line == 'Would `brew cleanup`:' ||
        line.start_with?("Would remove: #{cache}/") ||
        line == 'Run `brew bundle cleanup --force` to make these changes.'
    end
  end

  def collisions(home, targets)
    targets.map do |target|
      file = File.expand_path(target, home)
      next unless File.exist?(file) || File.symlink?(file)
      next if File.symlink?(file) && File.readlink(file).match?(%r{^/nix/store/[^/]+-home-manager-files/})
      "Unmanaged target: #{file}"
    end
  end

  def brew_risks(brewfile)
    brew = '/opt/homebrew/bin/brew'
    unless File.executable?(brew)
      abort 'Homebrew missing from existing prefix' if File.directory?('/opt/homebrew/Cellar')
      puts 'No Apple Silicon Homebrew prefix yet.'
      return []
    end
    ENV.update('HOMEBREW_NO_AUTO_UPDATE' => '1', 'HOMEBREW_NO_ANALYTICS' => '1')
    abort 'Unset Homebrew force options first' if ENV.keys.any? { |key| key.match?(/^HOMEBREW_.*FORCE/) }
    Tempfile.create('preflight') do |file|
      file.write(brewfile)
      file.flush
      args = [brew, 'bundle', 'cleanup', "--file=#{file.path}"]
      out, err, status = Open3.capture3(*args)
      messages = err.lines.reject { |line| line.start_with?('Warning: Skipping ') }.join
      unless status.success?
        return ["Homebrew refused cleanup. Review the preview below.", out, messages] if out.include?('Would uninstall') || out.include?('Would untap')
        abort "Cleanup preview failed: #{messages}#{out}"
      end
      puts out
      risks = cleanup_risks(out + messages, capture(brew, '--cache').strip)
      installed = capture(brew, 'list', '--cask', '--full-name').lines.map(&:strip)
      installed.each do |name|
        risks << "Undeclared cask: #{name}" unless brewfile.include?("cask \"#{name}\"")
      end
      if File.directory?('/Applications/Orca.app') && !installed.include?('stablyai/orca/orca')
        risks << 'Existing Orca app has a different installation source'
      end
      risks
    end
  end

  def run
    Dir.chdir(File.expand_path('..', __dir__))
    home = Dir.home
    link = File.join(home, '.dotfiles')
    abort 'Unexpected ~/.dotfiles target' if (File.exist?(link) || File.symlink?(link)) && !File.identical?(link, Dir.pwd)
    query = <<~NIX
      c: let h = c.home-manager.users.${c.system.primaryUser}; d = c.system.defaults;
      in {
        user = c.system.primaryUser;
        inherit (c.homebrew) brewfile;
        files = builtins.map (f: f.target) (builtins.attrValues h.home.file);
        agents = builtins.attrNames h.launchd.agents;
        defaults = builtins.mapAttrs (_: attrs: builtins.removeAttrs attrs (builtins.filter (k: attrs.${k} == null) (builtins.attrNames attrs)))
          { inherit (d) NSGlobalDomain dock finder trackpad; orca = d.CustomUserPreferences."com.stablyai.orca"; };
      }
    NIX
    config = JSON.parse(capture('nix', 'eval', '--no-write-lock-file', '--json',
                                '.#darwinConfigurations.mac.config', '--apply', query))
    abort 'Wrong target user' unless config['user'] == capture('id', '-un').strip
    risks = collisions(home, config['files']).compact
    puts "Checked #{config['files'].length} paths. LaunchAgents: #{config['agents'].join(', ')}"
    config['agents'].each do |agent|
      label = "org.nix-community.home.#{agent}"
      plist = File.join(home, 'Library/LaunchAgents', label + '.plist')
      next unless File.exist?(plist)
      actual = capture('/usr/libexec/PlistBuddy', '-c', 'Print :Label', plist).strip
      risks << "Unexpected LaunchAgent: #{plist}" unless actual == label
    end
    domains = {'orca'=>'com.stablyai.orca', 'dock'=>'com.apple.dock', 'finder'=>'com.apple.finder', 'trackpad'=>'com.apple.AppleMultitouchTrackpad'}
    config['defaults'].each do |group, attrs|
      attrs.each do |key, value|
        current, _, status = Open3.capture3('/usr/bin/defaults', 'read', domains.fetch(group, group), key)
        expected = {true=>'1', false=>'0'}.fetch(value, value.to_s)
        actual = {'NO'=>'0', 'YES'=>'1'}.fetch(current.strip, current.strip)
        next if status.success? && actual == expected
        puts "Preference change: #{group}.#{key} -> #{expected}"
      end
    end
    %w[.claude/settings.json .config/slack-agent-gateway/env .config/slack-copilot/env].each do |name|
      puts "Missing local configuration: #{name}" unless File.file?(File.join(home, name))
    end
    puts "Current system: #{File.realpath('/run/current-system')}" if File.exist?('/run/current-system')
    puts "Homebrew additions and changes:" if File.exist?('/run/current-system/activate')
    if File.exist?('/run/current-system/activate')
      previous = File.read('/run/current-system/activate')[%r{/nix/store/[a-z0-9]+-Brewfile}]
      if previous && File.file?(previous)
        old = File.readlines(previous)
        new_lines = config.fetch('brewfile').lines
        (new_lines - old).grep(/^(brew|tap|cask) /).each { |line| puts "+ #{line}" }
        (old - new_lines).grep(/^(brew|tap|cask) /).each { |line| puts "- #{line}" }
      end
    end
    risks.concat(brew_risks(config.fetch('brewfile')))
    abort "Switch blocked. Review configuration and rerun.\n#{risks.join("\n")}" unless risks.empty?
    puts 'Preflight passed.'
  end
end

Preflight.run if $PROGRAM_NAME == __FILE__
