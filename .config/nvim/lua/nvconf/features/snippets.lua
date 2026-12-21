-- Insert-mode snippets per language: type a trigger and Tab (`sout<Tab>`, `for<Tab>`, ...) and the
-- statement goes in through nvim's own vim.snippet, the cursor on its first placeholder (the
-- variable, the loop bound, between the quotes or the tags). Type over the placeholder, then Tab
-- jumps to the end of the snippet (with the completion menu closed); Esc just leaves insert mode.
--
-- The placeholders replace the old maps' searches back for the spot (B118: they changed the last
-- search pattern) and land where each statement needs typing (B116 html, B117 sh, B119 / N43 js).
-- A body is snippet text: $1, ${1:x} a placeholder, $0 the end, \$ a dollar sign, \t one indent
-- level; a function body is called each time (the date).
local F = require('nvconf.core.flags')
local keymap = require('nvconf.core.keymap')

local M = {}

local TAB = '<Tab>'
local DATE_FORMAT = '%Y-%m-%d %a'
local LINE_WIDTH = 82
local OLINE_WIDTH = 42

-- what each trigger types, for the maps' descriptions
M.DESCS = {
  sout = 'print a string',
  souti = 'print an int variable',
  souts = 'print a string variable',
  soutb = 'print a bool variable',
  soutf = 'print a float with 2 decimals',
  soutd = 'print a double with 6 decimals',
  soutc = 'print a char',
  soutp = 'print an address (or the value)',
  ['for'] = 'a counting for loop',
  fore = 'a for-each loop',
  psvm = 'public static void main',
  line = 'a line of dashes',
  oline = 'a line of stars',
  date = "today's date in <-- -->",
  ['<i'] = '<em></em>',
  ['<b'] = '<b></b>',
  ['<h1'] = '<h1></h1>',
  ['<h2'] = '<h2></h2>',
  ['<im'] = '<img></img>',
}

local C_FOR = 'for(int i = 0; i < ${1:val}; i++){\n\t$0\n}'

---@class nvconf.SnippetGroup
---@field name string the buffer set's name: snippets.<name>
---@field filetypes string[]
---@field snippets table<string, string|fun():string> trigger (without Tab) -> body

---@type nvconf.SnippetGroup[]
M.GROUPS = {
  {
    name = 'prose',
    filetypes = { 'vtxt', 'vimwiki', 'wiki', 'text', 'markdown' },
    snippets = {
      line = string.rep('-', LINE_WIDTH) .. '\n$0',
      oline = string.rep('*', OLINE_WIDTH) .. '\n$0',
      date = function()
        return '<-- ' .. vim.fn.strftime(DATE_FORMAT) .. ' -->$0'
      end,
    },
  },
  {
    name = 'html',
    filetypes = { 'html' },
    snippets = {
      ['<i'] = '<em>$1</em> $0',
      ['<b'] = '<b>$1</b> $0',
      ['<h1'] = '<h1>$1</h1> $0',
      ['<h2'] = '<h2>$1</h2> $0',
      ['<im'] = '<img>$1</img> $0',
    },
  },
  {
    name = 'c',
    filetypes = { 'c' },
    snippets = {
      sout = 'printf("$1");$0',
      souti = 'printf("x: %d\\n", ${1:x});$0',
      souts = 'printf("x: %s\\n", ${1:x});$0',
      soutb = 'printf("x: %s\\n", ${1:x} ? "true" : "false");$0',
      soutf = 'printf("x: %.2f\\n", ${1:x});$0',
      soutd = 'printf("x: %.6f\\n", ${1:x});$0',
      soutc = 'printf("x: %c\\n", ${1:x});$0',
      soutp = 'printf("x: %p\\n", (void*)&${1:x});$0',
      ['for'] = C_FOR,
      fore = 'for (int i = 0; i < ${2:length}; i++) {\n\tprintf("El: %d\\n", ${1:arr}[i]);\n}$0',
    },
  },
  {
    name = 'cpp',
    filetypes = { 'cpp' },
    snippets = {
      sout = 'std::cout << "$1" << std::endl;$0',
      souti = 'std::cout << "x: " << ${1:x} << std::endl;$0',
      souts = 'std::cout << "x: " << ${1:x} << std::endl;$0',
      soutb = 'std::cout << "x: " << (${1:x} ? "true" : "false") << std::endl;$0',
      soutf = 'std::cout << "x: " << std::fixed << std::setprecision(2) << ${1:x} << std::endl;$0',
      soutd = 'std::cout << "x: " << std::fixed << std::setprecision(6) << ${1:x} << std::endl;$0',
      soutc = 'std::cout << "x: " << static_cast<char>(${1:x}) << std::endl;$0',
      soutp = 'std::cout << "x: " << &${1:x} << std::endl;$0',
      ['for'] = C_FOR,
      fore = 'for (auto& el : ${1:arr}) {\n\t$0\n}',
    },
  },
  {
    name = 'cs',
    filetypes = { 'cs' },
    snippets = {
      sout = 'Console.WriteLine("$1");$0',
      souti = 'Console.WriteLine(\\$"x: {${1:x}}");$0',
      souts = 'Console.WriteLine(\\$"x: {${1:x}}");$0',
      soutb = 'Console.WriteLine(\\$"x: {${1:x}}");$0',
      soutf = 'Console.WriteLine(\\$"x: {${1:x}:F2}");$0',
      soutd = 'Console.WriteLine(\\$"x: {${1:x}:F6}");$0',
      soutc = 'Console.WriteLine(\\$"x: {(char)${1:x}}");$0',
      soutp = 'Console.WriteLine(\\$"x: {${1:x}}");$0',
      fore = 'foreach (var x in ${1:obj})\n{\n\t$0\n}',
      ['for'] = C_FOR,
    },
  },
  {
    name = 'go',
    filetypes = { 'go' },
    snippets = {
      sout = 'fmt.Println("$1");$0',
      souti = 'fmt.Printf("x: %d\\n", ${1:x})$0',
      souts = 'fmt.Printf("x: %s\\n", ${1:x})$0',
      soutb = 'fmt.Printf("x: %t\\n", ${1:x})$0',
      soutf = 'fmt.Printf("x: %.2f\\n", ${1:x})$0',
      soutd = 'fmt.Printf("x: %.6f\\n", ${1:x})$0',
      soutc = 'fmt.Printf("x: %c\\n", ${1:x})$0',
      soutp = 'fmt.Printf("x: %p\\n", &${1:x})$0',
      ['for'] = 'for i := 0; i < ${1:val}; i++ {\n\t$0\n}',
      fore = 'for idx, el := range ${1:arr} {\n\t$0\n}',
    },
  },
  {
    name = 'java',
    filetypes = { 'java' },
    snippets = {
      sout = 'System.out.println("$1");$0',
      souti = 'System.out.println("x: " + ${1:x});$0',
      souts = 'System.out.println("x: " + ${1:x});$0',
      soutb = 'System.out.println("x: " + (${1:x} ? "true" : "false"));$0',
      soutf = 'System.out.printf("x: %.2f%n", ${1:x});$0',
      soutd = 'System.out.printf("x: %.6f%n", ${1:x});$0',
      soutc = 'System.out.println("x: " + (char)${1:x});$0',
      soutp = 'System.out.println("x: " + ${1:x});$0',
      fore = 'for (String s : ${1:obj}){\n\t$0\n}',
      ['for'] = C_FOR,
      psvm = 'public static void main(String[] args){\n\t$0\n}',
    },
  },
  {
    name = 'js',
    filetypes = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
    snippets = {
      sout = 'console.log("$1");$0',
      souti = 'console.log(`x: \\${${1:x}}`);$0',
      souts = 'console.log(`x: \\${${1:x}}`);$0',
      soutb = 'console.log(`x: \\${${1:x} ? "true" : "false"}`);$0',
      soutf = 'console.log(`x: \\${${1:x}.toFixed(2)}`);$0',
      soutd = 'console.log(`x: \\${${1:x}.toFixed(6)}`);$0',
      soutc = 'console.log(`x: \\${String.fromCharCode(${1:x})}`);$0',
      soutp = 'console.log(`x: \\${${1:x}}`);$0',
      ['for'] = 'for (let i = 0; i < ${1:val}; i++) {\n\t$0\n}',
      fore = '${1:arr}.forEach(el => {\n\t$0\n});',
    },
  },
  {
    name = 'lua',
    filetypes = { 'lua' },
    snippets = {
      sout = 'print("$1")$0',
      souti = 'print("x: " .. ${1:x})$0',
      souts = 'print("x: " .. ${1:x})$0',
      soutb = 'print("x: " .. (${1:x} and "true" or "false"))$0',
      soutf = 'print(string.format("x: %.2f", ${1:x}))$0',
      soutd = 'print(string.format("x: %.6f", ${1:x}))$0',
      soutc = 'print("x: " .. string.char(${1:x}))$0',
      soutp = 'print("x: " .. tostring(${1:x}))$0',
      ['for'] = 'for i = 1, ${1:val}, 1 do\n\t$0\nend',
      fore = 'for i, el in ipairs(${1:arr}) do\n\t$0\nend',
    },
  },
  {
    name = 'php',
    filetypes = { 'php' },
    snippets = {
      sout = 'echo "$1";$0',
      souti = 'echo "x: \\$${1:x}\\n";$0',
      souts = 'echo "x: \\$${1:x}\\n";$0',
      soutb = 'echo "x: " . (\\$${1:x} ? "true" : "false") . "\\n";$0',
      soutf = 'echo "x: " . number_format(\\$${1:x}, 2) . "\\n";$0',
      soutd = 'echo "x: " . number_format(\\$${1:x}, 6) . "\\n";$0',
      soutc = 'echo "x: " . chr(\\$${1:x}) . "\\n";$0',
      soutp = 'echo "x: " . \\$${1:x} . "\\n";$0',
      ['for'] = 'for (\\$i = 0; \\$i < \\$${1:val}; \\$i++) {\n\t$0\n}',
      fore = 'foreach (\\$${1:arr} as \\$el) {\n\t$0\n}',
    },
  },
  {
    name = 'python',
    filetypes = { 'python' },
    snippets = {
      sout = 'print("$1")$0',
      souti = 'print(f"x: {${1:x}}")$0',
      souts = 'print(f"x: {${1:x}}")$0',
      soutb = "print(f\"x: {'true' if ${1:x} else 'false'}\")$0",
      soutf = 'print(f"x: {${1:x}:.2f}")$0',
      soutd = 'print(f"x: {${1:x}:.6f}")$0',
      soutc = 'print(f"x: {chr(${1:x})}")$0',
      soutp = 'print(f"x: {${1:x}}")$0',
      ['for'] = 'for i in range($1):$0',
      fore = 'for i in $1:$0',
    },
  },
  {
    name = 'rust',
    filetypes = { 'rust' },
    snippets = {
      sout = 'println!("$1");$0',
      souti = 'println!("x: {}", ${1:x});$0',
      souts = 'println!("x: {}", ${1:x});$0',
      soutb = 'println!("x: {}", if ${1:x} { "true" } else { "false" });$0',
      soutf = 'println!("x: {:.2}", ${1:x});$0',
      soutd = 'println!("x: {:.6}", ${1:x});$0',
      soutc = 'println!("x: {}", ${1:x} as char);$0',
      soutp = 'println!("x: {:p}", &${1:x});$0',
      ['for'] = 'for i in 0..${1:val} {\n\t$0\n}',
      fore = 'for el in ${1:arr}.iter() {\n\t$0\n}',
    },
  },
  {
    name = 'sh',
    filetypes = { 'sh' },
    snippets = {
      sout = 'echo "$1";$0',
      souti = 'echo "x: \\$${1:x}";$0',
      souts = 'echo "x: \\$${1:x}";$0',
      soutb = 'if [ "\\$${1:x}" = "true" ]; then echo "x: true"; else echo "x: false"; fi;$0',
      soutf = 'printf "x: %.2f\\n" "\\$${1:x}";$0',
      ['for'] = 'for i in {1..10}; do\n\techo "Element: \\$i"\n\t$0\ndone',
      fore = 'for item in "\\${array[@]}"; do\n\techo "Item: \\$item"\n\t$0\ndone',
    },
  },
  {
    name = 'ps1',
    filetypes = { 'ps1' },
    snippets = {
      sout = 'Write-Host "$1" -ForegroundColor Cyan$0',
      souti = 'Write-Host "x: \\$${1:x}" -ForegroundColor Blue$0',
      souts = 'Write-Host "x: \\$${1:x}" -ForegroundColor Green$0',
      soutb = 'Write-Host ("x: " + (\\$${1:x}.ToString().ToLower())) -ForegroundColor Magenta$0',
      soutf = 'Write-Host ("x: " + "{0:N2}" -f \\$${1:x}) -ForegroundColor DarkBlue$0',
      ['for'] = 'for (\\$i = 0; \\$i -lt 10; \\$i++) {\n\tWrite-Host "Element: \\$i" -ForegroundColor Yellow\n\t$0\n}',
      fore = 'foreach (\\$item in \\$array) {\n\tWrite-Host "Item: \\$item" -ForegroundColor DarkYellow\n\t$0\n}',
    },
  },
}

---Expands a snippet body at the cursor (insert mode).
---@param body string|fun():string
function M.expand(body)
  vim.snippet.expand(type(body) == 'function' and body() or body --[[@as string]])
end

---The group of a filetype (nil when it has none).
---@param filetype string
---@return nvconf.SnippetGroup?
function M.group_of(filetype)
  for _, g in ipairs(M.GROUPS) do
    if vim.tbl_contains(g.filetypes, filetype) then
      return g
    end
  end
  return nil
end

function M.setup()
  for _, g in ipairs(M.GROUPS) do
    local defs = {}
    for trigger, body in pairs(g.snippets) do
      table.insert(defs, {
        trigger .. TAB,
        function()
          M.expand(body)
        end,
        mode = F.mode.I,
        desc = 'Snippet: ' .. M.DESCS[trigger],
      })
    end
    table.sort(defs, function(a, b)
      return a[1] < b[1]
    end)
    keymap.buffer_set('snippets.' .. g.name, defs, { filetypes = g.filetypes })
  end
end

return M
