One small project per language server, for tests/spec/lsp_servers_spec.lua (the `check` of each
row in lua/nvconf/lsp/servers.lua): a `greet` function (`Greet`, `Get-Greeting`) defined first
and called last, so hover at the call shows it and go-to-definition lands on its first line.
The YAML, SQL, JSON, HTML and CSS files only need a client to attach.
