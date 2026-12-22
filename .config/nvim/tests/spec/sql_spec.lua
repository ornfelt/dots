-- nvconf.features.sql: the header reader (B121), the statements per engine (B123), the SqlExec
-- headers and lists (cnfa / cnf / cnfd / cnfs, I48) from a scratch SqlExec tree, sqls following
-- the header through a stand-in server (B122), SqlMiniLsp's commands through another (B76).
local t = dofile(vim.env.NVCONF_TESTS .. '/helpers.lua')
local sql = require('nvconf.features.sql')
local sources = require('nvconf.features.sql.sources')
local templates = require('nvconf.features.sql.templates')

t.no_servers()

local EXECUTE = 'workspace/executeCommand'
local CUSTOM_SQL = 'UseCustomLspForSql'
local WAIT_MS = 2000
-- SqlExec's splitter (SqlSplitter.cs): a PL/SQL block starts with one of these words at the start
-- of a statement and ends at a line that is only END [name];
local ORACLE_BLOCK_END = '^END%s*[%w_$#"]*%s*;%s*$'
local PLSQL_STARTS = { '^%s*DECLARE%f[^%w_]', '^%s*BEGIN%f[^%w_]' }
local PLSQL_CREATE = '^%s*CREATE%s+'
local PLSQL_KINDS = { 'FUNCTION', 'PROCEDURE', 'PACKAGE', 'TRIGGER', 'TYPE' }

---@param line string
---@return boolean
local function plsql_start(line)
  local up = line:upper()
  for _, p in ipairs(PLSQL_STARTS) do
    if up:match(p) then
      return true
    end
  end
  local rest = up:match(PLSQL_CREATE .. '(.*)')
  if not rest then
    return false
  end
  rest = rest:gsub('^OR%s+REPLACE%s+', ''):gsub('^N?O?N?EDITIONABLE%s+', '')
  for _, k in ipairs(PLSQL_KINDS) do
    if rest:match('^' .. k .. '%f[^%w_]') then
      return true
    end
  end
  return false
end

local PROGRAM_CS = {
  '        if (q.Contains("-- env: ") && q.Contains("-- engine: "))',
  '            var s when s.Contains("engine: oracle", StringComparison.OrdinalIgnoreCase) => "oracle",',
  '            var s when s.Contains("engine: sqlite", StringComparison.OrdinalIgnoreCase) => "sqlite",',
  '            var s when s.Contains("engine: MySQL", StringComparison.OrdinalIgnoreCase) => "mysql",',
  '            var s when s.Contains("engine: postgre", StringComparison.OrdinalIgnoreCase) => "postgre",',
  '            var s when s.Contains("engine: mysql", StringComparison.OrdinalIgnoreCase) => "mysql",',
  '            Console.WriteLine($"Using engine: {sqlEngine}");',
}
local APPSETTINGS = {
  '\239\187\191{',
  '  "ConnectionStrings": {',
  '    // Oracle',
  '    "oracle_s1_dev": "a",',
  '    "oracle_s1_test": "a",',
  '',
  '    "sql_server_shop_local": "b",',
  '    "sql_server_shop_dev": "b",',
  '    "MySQL_Game_World_Local": "c",',
  '    "sqlite_notes_local": "d"',
  '  },',
  '  "Logging": { "not_an_env": "e" }',
  '}',
}
local DBS = {
  ['mysql_game_world.txt'] = { 'game_world', 'creature', 'item_template', 'bad name' },
  ['sqlserver_shop.txt'] = { 'shop', 'Orders', 'customers' },
  ['oracle_s1.txt'] = { 's1', 'accounts' },
  ['mysql_shop_archive.txt'] = { 'shop_archive', 'orders' },
}

---A scratch SqlExec tree under a scratch code_root_dir; returns that dir and the my_sql dir.
---@param opts? { no_settings?: boolean }
---@return string root, string my_sql
local function tree(opts)
  local root = t.tmpdir('code root')
  local my_sql = vim.fs.joinpath(root, sources.DIR)
  t.write(vim.fs.joinpath(my_sql, 'SqlExec/SqlExec/Program.cs'), PROGRAM_CS)
  if not (opts and opts.no_settings) then
    t.write(vim.fs.joinpath(my_sql, 'SqlExec/SqlExec/appsettings.json'), APPSETTINGS)
  end
  for name, lines in pairs(DBS) do
    t.write(vim.fs.joinpath(my_sql, 'config/dbs', name), lines)
  end
  t.write(vim.fs.joinpath(my_sql, 'config/mysql_scripts.txt'), { 'show databases;', 'show tables;' })
  return root, my_sql
end

---A sql buffer holding lines.
---@param lines string[]
---@param pos? integer[]
local function sql_buf(lines, pos)
  t.buf(lines, pos)
  vim.bo.filetype = 'sql'
end

---Types keys in insert mode at the end of the cursor line.
---@param keys string
local function type_at_end(keys)
  t.feed('A' .. keys .. '<Esc>')
end

t.describe('the header', function()
  t.it('-- engine: and --engine: both count, anywhere in the buffer, the first of each (B121)', function()
    sql_buf({ 'select 1;', '', '', '-- engine: SQL_Server', '--env: Shop_Local', '--engine: mysql' })
    t.eq({ engine = 'sql_server', env = 'shop_local' }, sql.header())
    sql_buf({ 'select 1;' })
    t.eq({}, sql.header())
  end)
end)

t.describe('the statements', function()
  t.it('souti under -- engine: sql_server types T-SQL below the line, the cursor on the blank line after (B121)', function()
    sql_buf({ '-- engine: sql_server', '--env: shop_local', 'x' }, { 3, 0 })
    type_at_end('souti<Tab>')
    t.eq({ '-- engine: sql_server', '--env: shop_local', 'x', 'DECLARE @intVar INT = 100;', 'SELECT @intVar AS intVar;', '' }, t.lines())
    t.eq(6, vim.api.nvim_win_get_cursor(0)[1])
  end)
  t.it('no header and an unknown engine use the MySQL statements', function()
    sql_buf({ '' })
    type_at_end('sout<Tab>')
    t.eq({ '', 'SET @x = 42;', "SET @s = 'Hello';", 'SELECT @x AS x, @s AS s;', '' }, t.lines())
    t.eq(templates.get('proc', 'mysql'), templates.get('proc', 'redis'))
  end)
  t.it("every Oracle statement splits as SqlExec splits it: whole PL/SQL blocks, none left open (B123)", function()
    local want = { func = 2, proc = 2, view = 2, sout = 1, souti = 1, souts = 1, soutb = 1, soutf = 1, soutd = 1 }
    for _, name in ipairs(templates.names()) do
      local lines = templates.get(name, 'oracle')
      local statements, current, in_block = 0, {}, false
      for _, line in ipairs(lines) do
        if not in_block and #current == 0 and plsql_start(line) then
          in_block = true
        end
        table.insert(current, line)
        if in_block and line:upper():match(ORACLE_BLOCK_END) then
          statements, current, in_block = statements + 1, {}, false
        elseif not in_block and line:match(';%s*$') then
          statements, current = statements + 1, {}
        end
      end
      t.eq({ want[name], false, {} }, { statements, in_block, current }, name .. ': ' .. table.concat(lines, ' | '))
    end
  end)
  if vim.fn.executable('python3') == 1 then
    t.it('every SQLite statement runs in sqlite3 and selects its value (B123)', function()
      local script = [[
import sqlite3, sys
con = sqlite3.connect(':memory:')
out = []
for stmt in sys.stdin.read().split('\n\n'):
    rows = []
    for part in [p for p in stmt.split(';') if p.strip() and not p.strip().startswith('--')]:
        rows = con.execute(part).fetchall()
    out.append(repr(rows))
print('\n'.join(out))
]]
      local names = templates.names()
      local input = {}
      for _, name in ipairs(names) do
        table.insert(input, table.concat(templates.get(name, 'sqlite'), '\n'))
      end
      local r = vim.system({ 'python3', '-I', '-c', script }, { stdin = table.concat(input, '\n\n'), text = true }):wait()
      t.eq(0, r.code, r.stderr)
      local got = vim.split(vim.trim(r.stdout), '\n')
      local want = {
        func = '[]',
        proc = '[]',
        sout = "[(42, 'Hello')]",
        soutb = '[(1,)]',
        soutd = '[(3.14159265359,)]',
        soutf = '[(3.14,)]',
        souti = '[(100,)]',
        souts = "[('World',)]",
        view = '[(1,)]',
      }
      for i, name in ipairs(names) do
        t.eq(want[name], got[i], name)
      end
    end)
  end
end)

t.describe('the SqlExec headers', function()
  t.it('cnfa lists every engine (sql_server first) and one env per database, BOM and comments skipped', function()
    local root = tree()
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ '' })
      type_at_end('cnfa<Tab>')
      t.eq({
        '--engine: sql_server, oracle, sqlite, mysql, postgre',
        '--env: oracle_s1_dev, sql_server_shop_local, mysql_game_world_local, sqlite_notes_local',
        '',
      }, t.lines())
    end)
  end)
  t.it('cnfa without appsettings.json still types the engines and says what is missing (I48)', function()
    local root = tree({ no_settings = true })
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ '' })
      local msgs = t.notifications(function()
        type_at_end('cnfa<Tab>')
      end)
      t.eq({ '--engine: sql_server, oracle, sqlite, mysql, postgre', '--env: ', '' }, t.lines())
      t.eq(1, #msgs)
      t.truthy(msgs[1][1]:find('appsettings.json', 1, true))
    end)
  end)
  t.it('cnf: the databases with the tables the buffer selects from, envs with their suffix (s1: _dev)', function()
    local root = tree()
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ 'select * from [shop].[dbo].[Orders] o', 'union select * from accounts', '' }, { 3, 0 })
      type_at_end('cnf<Tab>')
      t.eq({
        'select * from [shop].[dbo].[Orders] o',
        'union select * from accounts',
        '--engine: mysql, oracle, sql_server',
        '--env: shop_archive_local, s1_dev, shop_local',
        '',
      }, t.lines())
    end)
  end)
  t.it('cnf with no known table says so and types nothing', function()
    local root = tree()
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ 'select * from nowhere;', '' }, { 2, 0 })
      local msgs = t.notifications(function()
        type_at_end('cnf<Tab>')
      end)
      t.eq({ 'select * from nowhere;', '' }, t.lines())
      t.eq('No matching databases found.', msgs[1][1])
    end)
  end)
end)

t.describe('the lists', function()
  t.it("cnfd: the header database's tables in the engine's syntax, bad names skipped", function()
    local root = tree()
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ '--engine: mysql', '--env: game_world_local', '' }, { 3, 0 })
      type_at_end('cnfd<Tab>')
      t.eq({ '--engine: mysql', '--env: game_world_local', 'select * from creature limit 100;', 'select * from item_template limit 100;' }, t.lines())
      sql_buf({ '-- engine: sql_server', '-- env: shop_dev', '' }, { 3, 0 })
      type_at_end('cnfd<Tab>')
      t.eq({ 'select top 100 * from orders;', 'select top 100 * from customers;' }, vim.list_slice(t.lines(), 3))
      sql_buf({ '-- engine: oracle', '-- env: s1_dev', '' }, { 3, 0 })
      type_at_end('cnfd<Tab>')
      t.eq({ 'select * from accounts where rownum <= 100;' }, vim.list_slice(t.lines(), 3))
    end)
  end)
  t.it('cnfd without a header or with an unknown env says so', function()
    local root = tree()
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ '' })
      local msgs = t.notifications(function()
        type_at_end('cnfd<Tab>')
      end)
      t.eq('Engine or environment not found in the current buffer.', msgs[1][1])
      sql_buf({ '--engine: mysql', '--env: other_local', '' }, { 3, 0 })
      msgs = t.notifications(function()
        type_at_end('cnfd<Tab>')
      end)
      t.eq('No matching database file found for the environment: other', msgs[1][1])
    end)
  end)
  t.it("cnfs: the engine's scripts below the line; a missing file and an unknown engine say so", function()
    local root = tree()
    t.with_env({ code_root_dir = root }, function()
      sql_buf({ '--engine: mysql' })
      type_at_end('cnfs<Tab>')
      t.eq({ '--engine: mysql', 'show databases;', 'show tables;', '' }, t.lines())
      sql_buf({ '--engine: oracle' })
      local msgs = t.notifications(function()
        type_at_end('cnfs<Tab>')
      end)
      t.truthy(msgs[1][1]:find("Scripts file not found for engine 'oracle'", 1, true))
      sql_buf({ '--engine: redis' })
      msgs = t.notifications(function()
        type_at_end('cnfs<Tab>')
      end)
      t.eq("Unsupported SQL engine: 'redis'", msgs[1][1])
    end)
  end)
  t.it('the keys are insert-mode keys of sql buffers only', function()
    sql_buf({ '' })
    t.truthy(vim.fn.maparg('cnfa<Tab>', 'i', false, true).buffer == 1)
    t.eq('', vim.fn.maparg('cnfa<Tab>', 'n'))
    t.buf({ '' })
    vim.bo.filetype = 'lua'
    t.eq('', vim.fn.maparg('cnfa<Tab>', 'i'))
  end)
end)

---Stops a stand-in server and waits until it is gone.
---@param client vim.lsp.Client
local function stop(client)
  client:stop()
  t.truthy(vim.wait(WAIT_MS, function()
    return vim.lsp.get_client_by_id(client.id) == nil
  end), client.name .. ' stopped')
end

---A scratch HOME with an sqls connections file. The file's place on Windows does not follow HOME, so
---the module is pointed at this one there.
---@return string
local function sqls_home()
  local home = t.tmpdir('home')
  local file = vim.fs.joinpath(home, 'Documents/local/sqls_config.txt')
  if vim.fn.has('win32') == 1 then
    require('nvconf.lsp.sqls').config_path = function()
      return file
    end
  end
  t.write(file, {
    '# made up',
    'mysql: u:p@tcp(127.0.0.1:9)/game_world',
    'mssql: sqlserver://u:p@127.0.0.1:9?database=onebackoffice',
    'mssql: sqlserver://u:p@127.0.0.1:9?database=shop',
    'mysql: u:p@tcp(127.0.0.1:9)/shop',
  })
  return home
end

---A stand-in sqls on buf; returns the switch indexes it was asked, in order.
---@param buf integer
---@return string[] switches, vim.lsp.Client client
local function fake_sqls(buf)
  local switches = {}
  local client = t.fake_lsp(buf, { executeCommandProvider = { commands = { 'switchConnections' } } }, {
    [EXECUTE] = function(params)
      if params.command == 'switchConnections' then
        table.insert(switches, params.arguments[1])
      end
      return nil
    end,
  }, 'sqls')
  vim.wait(WAIT_MS, function()
    return #switches > 0
  end)
  return switches, client
end

t.describe('sqls follows the header (B122)', function()
  t.it("switches when it attaches and when another header's buffer is entered, never twice for the same connection", function()
    t.with_setting(CUSTOM_SQL, false, function()
    t.with_env({ HOME = sqls_home() }, function()
      local dir = t.tmpdir('sqls')
      vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/a.sql'))
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { '-- engine: sql_server', '-- env: 1bo_local' })
      local a = vim.api.nvim_get_current_buf()
      local msgs = {}
      local switches, client
      msgs = t.notifications(function()
        switches, client = fake_sqls(a)
      end)
      t.eq({ '2' }, switches)
      t.truthy(msgs[1][1]:find('[sqls] Switched to index 2', 1, true))
      vim.cmd('edit! ' .. vim.fn.fnameescape(dir .. '/b.sql'))
      local b = vim.api.nvim_get_current_buf()
      vim.api.nvim_buf_set_lines(b, 0, -1, false, { '--engine: mysql', '--env: shop_local' })
      msgs = t.notifications(function()
        vim.lsp.buf_attach_client(b, client.id)
        vim.wait(WAIT_MS, function()
          return #switches >= 2
        end)
        vim.cmd('buffer ' .. a)
        vim.wait(WAIT_MS, function()
          return #switches >= 3
        end)
      end)
      t.eq({ '2', '4', '2' }, switches)
      t.eq(2, #msgs)
      msgs = t.notifications(function()
        vim.cmd('buffer ' .. b)
        vim.cmd('enew')
        vim.cmd('buffer ' .. b)
        vim.wait(200)
      end)
      t.eq({ '2', '4', '2', '4' }, switches)
      t.eq(1, #msgs)
      msgs = t.notifications(function()
        vim.cmd('buffer ' .. b)
        vim.wait(200)
      end)
      t.eq({}, msgs)
      t.eq(4, #switches)
      msgs = t.notifications(function()
        type_at_end('switch<Tab>')
        vim.wait(WAIT_MS, function()
          return #switches >= 5
        end)
      end)
      t.eq('4', switches[5])
      t.truthy(msgs[1][1]:find('Switched to index 4', 1, true))
      t.eq({ '--engine: mysql', '--env: shop_local' }, t.lines())
      stop(client)
      vim.cmd('silent! %bwipe!')
    end)
    end)
  end)
  t.it('no matching connection warns once per buffer; UseCustomLspForSql on asks nothing', function()
    t.with_env({ HOME = sqls_home() }, function()
      sql_buf({ '--engine: oracle', '--env: s1_dev' })
      local buf = vim.api.nvim_get_current_buf()
      local switches, client, msgs
      t.with_setting(CUSTOM_SQL, false, function()
        msgs = t.notifications(function()
          switches, client = fake_sqls(buf)
          sql.switch(buf)
        end)
      end)
      t.eq({}, switches)
      t.eq(1, #msgs)
      t.eq("[sqls] No connection matches engine='oracle', env='s1'", msgs[1][1])
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, { '--engine: mysql', '--env: shop_local' })
      t.with_setting(CUSTOM_SQL, true, function()
        msgs = t.notifications(function()
          sql.switch(buf, true)
          vim.wait(200)
        end)
      end)
      t.eq({}, switches)
      t.eq({}, msgs)
      stop(client)
    end)
  end)
end)

t.describe('SqlMiniLsp', function()
  t.it(':SqlMiniDump shows the schema in one markdown split, a second dump reuses it (B76)', function()
    sql_buf({ 'select 1;' })
    local buf = vim.api.nvim_get_current_buf()
    local dumps = 0
    local client = t.fake_lsp(buf, { executeCommandProvider = { commands = { 'sqlmini.dump' } } }, {
      [EXECUTE] = function(params)
        if params.command == 'sqlmini.dump' then
          dumps = dumps + 1
          return '# Schema ' .. dumps .. '\r\n\r\n- creature\n'
        end
      end,
    }, 'sqlmini')
    local wins = #vim.api.nvim_tabpage_list_wins(0)
    vim.cmd('SqlMiniDump')
    t.truthy(vim.wait(WAIT_MS, function()
      return dumps == 1 and vim.fn.bufnr('SqlMiniSchema.md') > 0
    end), 'first dump')
    local schema = vim.fn.bufnr('SqlMiniSchema.md')
    t.eq({ '# Schema 1', '', '- creature' }, vim.api.nvim_buf_get_lines(schema, 0, -1, false))
    t.eq({ 'markdown', false }, { vim.bo[schema].filetype, vim.bo[schema].modifiable })
    t.eq(wins + 1, #vim.api.nvim_tabpage_list_wins(0))
    vim.cmd('wincmd p')
    local errors = t.notifications(function()
      vim.cmd('SqlMiniDump')
      t.truthy(vim.wait(WAIT_MS, function()
        return vim.api.nvim_buf_get_lines(schema, 0, 1, false)[1] == '# Schema 2'
      end), 'second dump')
    end)
    t.eq({}, errors)
    t.eq(wins + 1, #vim.api.nvim_tabpage_list_wins(0))
    vim.cmd('only')
    stop(client)
  end)
  t.it(':SqlMiniSwitch sends the preset; without the server it says so', function()
    sql_buf({ 'select 1;' })
    local buf = vim.api.nvim_get_current_buf()
    local sent
    local client = t.fake_lsp(buf, { executeCommandProvider = { commands = { 'sqlmini.switch' } } }, {
      [EXECUTE] = function(params)
        sent = params
        return true
      end,
    }, 'sqlmini')
    local msgs = t.notifications(function()
      vim.cmd('SqlMiniSwitch 2')
      vim.wait(WAIT_MS, function()
        return sent ~= nil
      end)
      vim.wait(100)
    end)
    t.eq({ command = 'sqlmini.switch', arguments = { { index = 2 } } }, sent)
    t.eq('SqlMiniLsp: switched to preset 2', msgs[1][1])
    t.eq({ '1', '2', '3' }, vim.fn.getcompletion('SqlMiniSwitch ', 'cmdline'))
    stop(client)
    msgs = t.notifications(function()
      vim.cmd('SqlMiniDump')
    end)
    t.eq('SqlMiniLsp not attached', msgs[1][1])
  end)
end)
