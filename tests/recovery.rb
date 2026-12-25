require_relative '../scripts/rollback'

def blocked
  yield
  raise 'Expected operation to be blocked'
rescue SystemExit => error
  raise if error.success?
end

line = "HOMEBREW_NO_AUTO_UPDATE=1 brew bundle --file='/nix/store/abc-Brewfile' --no-upgrade --zap --force-cleanup --force"
raise unless Rollback.bundle(line).last
raise if Rollback.bundle(line.split(' ', 2).last).last
blocked { Rollback.bundle('unknown activation') }
blocked { Rollback.bundle(line + '; unexpected') }
blocked { Rollback.bundle([line, line].join("\n")) }
blocked { Rollback.generation('../56') }
blocked { Rollback.generation('0') }

Dir.mktmpdir do |dir|
  source = "#{dir}/live.db"
  root = "#{dir}/data"
  SQLite3::Database.new(source) do |db|
    db.execute('PRAGMA journal_mode=WAL')
    db.execute('CREATE TABLE sessions (id INTEGER)')
    db.execute('INSERT INTO sessions VALUES (123)')
    Recovery.database(source, "#{root}/sessions.db")
    db.execute('DELETE FROM sessions')
  end
  SQLite3::Database.new("#{root}/sessions.db") do |db|
    raise unless db.get_first_value('SELECT id FROM sessions') == 123
  end
  File.symlink('/missing', "#{root}/link")
  manifest = JSON.generate('files' => Recovery.tree(root))
  File.write("#{dir}/manifest.json", manifest)
  File.write("#{dir}/SHA256", Digest::SHA256.hexdigest(manifest))
  Recovery.verify(dir)
  File.unlink("#{root}/link")
  blocked { Recovery.verify(dir) }
  File.write("#{dir}/manifest.json", '{}')
  blocked { Recovery.verify(dir) }
end
puts 'Recovery checks passed'
