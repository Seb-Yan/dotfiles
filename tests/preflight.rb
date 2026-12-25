require_relative '../scripts/preflight'
require 'tmpdir'

cache = '/home/example/cache'
abort unless Preflight.cleanup_risks("Would `brew cleanup`:\nWould remove: #{cache}/old.zip", cache).empty?
['Would uninstall casks:', 'Would untap:', 'Would uninstall formulae:', 'Would autoremove 2',
 'Would remove: /Applications/Orca.app', 'unknown cleanup action'].each do |message|
  abort message if Preflight.cleanup_risks(message, cache).empty?
end
Dir.mktmpdir do |dir|
  File.write(File.join(dir, 'local'), 'preserve')
  File.symlink('/nix/store/example-home-manager-files/test', File.join(dir, 'managed'))
  File.symlink('/other/path', File.join(dir, 'foreign'))
  risks = Preflight.collisions(dir, %w[local managed foreign missing]).compact
  abort unless risks.length == 2 && risks.first.end_with?('/local') && risks.last.end_with?('/foreign')
end
puts 'Preflight tests passed'
