-- The statements the SQL snippets type (sout<Tab>, func<Tab>, ...), in the syntax of the engine
-- the buffer's header names: sqlite, sql_server, oracle, and mysql's for any other engine (and for
-- a buffer with no header). Each one runs as it is through SqlExec (<M-x>): sqlite has no variables
-- or stored routines, so its statements select the values (B123: `PRAGMA x = 42` was ignored and
-- `SELECT x` failed); an Oracle block is one DECLARE / BEGIN ... END; with END; on its own line,
-- where SqlExec's splitter ends a PL/SQL block (B123: lone DECLARE statements).
local M = {}

-- the engine whose templates any engine without its own uses
M.DEFAULT = 'mysql'

---@type table<string, table<string, string[]>> name -> engine -> lines
M.TEMPLATES = {
  func = {
    sqlite = { '-- SQLite does not support stored functions' },
    sql_server = { 'CREATE FUNCTION x () RETURNS INT AS BEGIN RETURN 1; END;', 'SELECT dbo.x();' },
    oracle = { 'CREATE FUNCTION x RETURN NUMBER IS', 'BEGIN', '  RETURN 1;', 'END;', 'BEGIN DBMS_OUTPUT.PUT_LINE(x);', 'END;' },
    mysql = { 'DELIMITER //', 'CREATE FUNCTION x () RETURNS INT NO SQL BEGIN RETURN 1; END //', 'DELIMITER ;', 'SELECT x();' },
  },
  proc = {
    sqlite = { '-- SQLite does not support stored procedures' },
    sql_server = { "CREATE PROCEDURE x AS BEGIN PRINT 'Hello'; END;", 'EXEC x;' },
    oracle = { 'CREATE PROCEDURE x IS', 'BEGIN', '  NULL;', 'END;', 'BEGIN x;', 'END;' },
    mysql = { 'DELIMITER //', "CREATE PROCEDURE x () BEGIN SELECT 'Hello'; END //", 'DELIMITER ;', 'CALL x();' },
  },
  view = {
    sqlite = { 'CREATE VIEW x AS SELECT 1 AS col;', 'SELECT * FROM x;' },
    sql_server = { 'CREATE VIEW x AS SELECT 1 AS col;', 'SELECT * FROM x;' },
    oracle = { 'CREATE OR REPLACE VIEW x AS SELECT 1 AS col;', 'SELECT * FROM x;' },
    mysql = { 'CREATE VIEW x AS SELECT 1 AS col;', 'SELECT * FROM x;' },
  },
  sout = {
    sqlite = { "SELECT 42 AS x, 'Hello' AS s;" },
    sql_server = { 'DECLARE @x INT = 42;', "DECLARE @s NVARCHAR(50) = 'Hello';", 'SELECT @x AS x, @s AS s;' },
    oracle = { 'DECLARE', '  x NUMBER := 42;', "  s VARCHAR2(50) := 'Hello';", 'BEGIN', "  DBMS_OUTPUT.PUT_LINE(x || ' ' || s);", 'END;' },
    mysql = { 'SET @x = 42;', "SET @s = 'Hello';", 'SELECT @x AS x, @s AS s;' },
  },
  souti = {
    sqlite = { 'SELECT 100 AS intVar;' },
    sql_server = { 'DECLARE @intVar INT = 100;', 'SELECT @intVar AS intVar;' },
    oracle = { 'DECLARE', '  intVar NUMBER := 100;', 'BEGIN', '  DBMS_OUTPUT.PUT_LINE(intVar);', 'END;' },
    mysql = { 'SET @intVar = 100;', 'SELECT @intVar AS intVar;' },
  },
  souts = {
    sqlite = { "SELECT 'World' AS strVar;" },
    sql_server = { "DECLARE @strVar NVARCHAR(50) = 'World';", 'SELECT @strVar AS strVar;' },
    oracle = { 'DECLARE', "  strVar VARCHAR2(50) := 'World';", 'BEGIN', '  DBMS_OUTPUT.PUT_LINE(strVar);', 'END;' },
    mysql = { "SET @strVar = 'World';", 'SELECT @strVar AS strVar;' },
  },
  soutb = {
    sqlite = { 'SELECT TRUE AS boolVar;' },
    sql_server = { 'DECLARE @boolVar BIT = 1;', 'SELECT @boolVar AS boolVar;' },
    -- PUT_LINE takes no BOOLEAN before Oracle 23
    oracle = { 'DECLARE', '  boolVar BOOLEAN := TRUE;', 'BEGIN', "  DBMS_OUTPUT.PUT_LINE(CASE WHEN boolVar THEN 'TRUE' ELSE 'FALSE' END);", 'END;' },
    mysql = { 'SET @boolVar = TRUE;', 'SELECT @boolVar AS boolVar;' },
  },
  soutf = {
    sqlite = { 'SELECT 3.14 AS floatVar;' },
    sql_server = { 'DECLARE @floatVar FLOAT = 3.14;', 'SELECT @floatVar AS floatVar;' },
    oracle = { 'DECLARE', '  floatVar NUMBER := 3.14;', 'BEGIN', '  DBMS_OUTPUT.PUT_LINE(floatVar);', 'END;' },
    mysql = { 'SET @floatVar = 3.14;', 'SELECT @floatVar AS floatVar;' },
  },
  soutd = {
    sqlite = { 'SELECT 3.14159265359 AS doubleVar;' },
    sql_server = { 'DECLARE @doubleVar FLOAT = 3.14159265359;', 'SELECT @doubleVar AS doubleVar;' },
    oracle = { 'DECLARE', '  doubleVar NUMBER := 3.14159265359;', 'BEGIN', '  DBMS_OUTPUT.PUT_LINE(doubleVar);', 'END;' },
    mysql = { 'SET @doubleVar = 3.14159265359;', 'SELECT @doubleVar AS doubleVar;' },
  },
}

-- what each one types, for the maps' descriptions
M.DESCS = {
  func = 'a function and its call',
  proc = 'a procedure and its call',
  view = 'a view and a select of it',
  sout = 'two variables selected',
  souti = 'an int variable selected',
  souts = 'a string variable selected',
  soutb = 'a bool variable selected',
  soutf = 'a float variable selected',
  soutd = 'a double variable selected',
}

---A template's lines for an engine (nil engine: the default's).
---@param name string
---@param engine? string
---@return string[]
function M.get(name, engine)
  local t = M.TEMPLATES[name]
  return t[engine or M.DEFAULT] or t[M.DEFAULT]
end

---The template names, sorted.
---@return string[]
function M.names()
  local list = vim.tbl_keys(M.TEMPLATES)
  table.sort(list)
  return list
end

return M
