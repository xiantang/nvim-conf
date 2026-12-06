-- vim.lsp.set_log_level("ERROR")

if not (vim.lsp and vim.lsp.config and vim.lsp.enable) then
	vim.notify("vim.lsp.config/enable is missing (requires Neovim >= 0.11)", vim.log.levels.ERROR)
	return
end

-- fallback if lsp exit suddenly
--[[ vim.api.nvim_create_autocmd("LspDetach", {
	callback = function(args)
		-- print("detaching LSP..")
		local bufname = vim.fn.bufname(args.buf)
		-- if bufname:match("%.go$") then
		-- print("bufname " .. bufname)
		-- print("restarting LSP..")
		vim.cmd("LspStart")
		-- end
	end,
}) ]]
local lsp_formatting = function(bufnr)
	local cwd = vim.fn.getcwd()
	-- Use lua_ls for nvim-tree.lua project (EmmyLuaCodeStyle), otherwise use null-ls
	local is_nvim_tree_project = cwd:match("nvim%-tree%.lua")

	vim.lsp.buf.format({
		filter = function(client)
			if is_nvim_tree_project and vim.bo[bufnr].filetype == "lua" then
				return client.name == "lua_ls"
			end
			return client.name == "null-ls"
		end,
		bufnr = bufnr,
	})
end
-- if you want to set up formatting on save, you can use this as a callback
local augroup = vim.api.nvim_create_augroup("LspFormatting", {})
-- get function name in body of golang function
function _G.get_cur_go_func_name()
	-- get current line number
	local line = vim.api.nvim_win_get_cursor(0)[1]
	-- get current line
	local line_str = vim.api.nvim_buf_get_lines(0, line - 1, line, false)[1]
	-- get function name if not find, try to find in previous line
	-- for loop
	while not string.find(line_str, "func%s+([%w_]+)") do
		line = line - 1
		line_str = vim.api.nvim_buf_get_lines(0, line - 1, line, false)[1]
		if not line_str then
			return nil
		end
	end
	return string.match(line_str, "func%s+([%w_]+)")
end

local on_attach = function(client, bufnr)
	vim.cmd("syntax on")
	if client.name == "gopls" and not client.server_capabilities.semanticTokensProvider then
		local semantic = client.config.capabilities.textDocument.semanticTokens
		client.server_capabilities.semanticTokensProvider = {
			full = true,
			legend = { tokenModifiers = semantic.tokenModifiers, tokenTypes = semantic.tokenTypes },
			range = true,
		}
	end
	local function buf_set_keymap(...)
		vim.api.nvim_buf_set_keymap(bufnr, ...)
	end

	local function buf_set_option(...)
		vim.api.nvim_buf_set_option(bufnr, ...)
	end

	-- add to your shared on_attach callback
	if client:supports_method("textDocument/formatting") then
		vim.api.nvim_clear_autocmds({ group = augroup, buffer = bufnr })
		vim.api.nvim_create_autocmd("BufWritePre", {
			group = augroup,
			buffer = bufnr,
			callback = function()
				lsp_formatting(bufnr)
			end,
		})
	end
	-- end

	buf_set_option("omnifunc", "v:lua.vim.lsp.omnifunc")

	-- cousor hold for 3 seconds, show signature helper
	-- silent
	-- vim.api.nvim_command([[autocmd CursorHold  <buffer> lua vim.lsp.buf.hover() ]])
	-- Mappings.
	local opts = { noremap = true, silent = true }
	buf_set_keymap("n", "<Enter>", "<Nop>", opts)
	buf_set_keymap("n", "gD", "<cmd>lua vim.lsp.buf.type_definition()<CR>", opts)
	buf_set_keymap("n", "gd", "<cmd>lua vim.lsp.buf.definition()<CR>", opts)
	buf_set_keymap("n", "<Leader>gd", "<cmd>vsplit | lua vim.lsp.buf.definition()<CR>", opts)
	-- buf_set_keymap("n", "gv", "<cmd>lua vim.lsp.buf.peek_definition()<CR>", opts) -- Note: Native LSP doesn't have peek_definition
	-- buf_set_keymap("n", "<Leader>ga", "<cmd>lua vim.lsp.buf.code_action()<CR>", opts)
	-- -- coode action for extract function or variable
	-- buf_set_keymap("v", "ga", "<cmd>lua vim.lsp.bug.code_action()<CR>", opts)
	-- buf_set_keymap("v", "ga", "<cmd>lua vim.lsp.buf.range_code_action()<CR>", opts)
	buf_set_keymap("n", "K", "<cmd>lua vim.lsp.buf.hover()<CR>", opts)
	buf_set_keymap("n", "<space>dt", "<cmd>lua require('dap-go').debug_test()<CR>", opts)
	buf_set_keymap("n", "<space>wa", "<cmd>lua vim.lsp.buf.add_workspace_folder()<CR>", opts)
	buf_set_keymap("n", "<space>wr", "<cmd>lua vim.lsp.buf.remove_workspace_folder()<CR>", opts)
	buf_set_keymap("n", "<space>wl", "<cmd>lua print(vim.inspect(vim.lsp.buf.list_workspace_folders()))<CR>", opts)
	buf_set_keymap("n", "<space>rn", "<cmd>lua vim.lsp.buf.rename()<CR>", opts)
	vim.keymap.set("n", "<space>gr", vim.lsp.buf.references, opts)
	vim.keymap.set("n", "gi", vim.lsp.buf.implementation, opts)
	buf_set_keymap("n", "<Leader>f", ":lua vim.lsp.buf.format()<CR>", opts)
	-- if current buff end with _test.go, then set keymap for error
	local buf_name = vim.api.nvim_buf_get_name(bufnr)
	buf_set_keymap("n", "<space>ge", "<cmd>lua vim.diagnostic.jump({ count = 1, float = true })<CR>", opts)

	-- Set autocommands conditional on server_capabilities
	if client.server_capabilities.document_highlight then
		vim.api.nvim_exec(
			[[
      hi LspReferenceRead cterm=bold ctermbg=DarkMagenta guibg=LightYellow
      hi LspReferenceText cterm=bold ctermbg=DarkMagenta guibg=LightYellow
      hi LspReferenceWrite cterm=bold ctermbg=DarkMagenta guibg=LightYellow
      augroup lsp_document_highlight
        autocmd! * <buffer>
        autocmd CursorHold <buffer> lua vim.lsp.buf.document_highlight()
        autocmd CursorMoved <buffer> lua vim.lsp.buf.clear_references()
      augroup END
    ]],
			false
		)
	end
end

-- auto cmd

function gofumpt(timeoutms)
	-- get current file path
	local file_path = vim.api.nvim_buf_get_name(0)
	local command = string.format("!gofumpt -w %s", file_path)
	-- run cmd in background
	vim.cmd(command)
end

-- set up lspconfig

local common_servers = {
	-- "ocamllsp",
	-- "awk_ls",
	"sqlls",
	"jqls",
	"pyright",
	"bashls",
	"vimls",
	"ts_ls",
	"helm_ls",
	"terraformls",
	"rnix",
}

local capabilities = require("blink.cmp").get_lsp_capabilities()
capabilities.textDocument.foldingRange = {
	dynamicRegistration = false,
	lineFoldingOnly = true,
}
capabilities.workspace = capabilities.workspace or {}
capabilities.workspace.workspaceFolders = true
capabilities.workspace.didChangeWatchedFiles = capabilities.workspace.didChangeWatchedFiles or {}
capabilities.workspace.didChangeWatchedFiles.dynamicRegistration = true
local function setup_server(server, opts)
	local config = vim.tbl_deep_extend("force", {
		on_attach = on_attach,
		capabilities = capabilities,
	}, opts or {})

	vim.lsp.config(server, config)
	vim.lsp.enable(server)
end

for _, server in ipairs(common_servers) do
	setup_server(server)
end

setup_server("lua_ls", {
	settings = {
		Lua = {
			runtime = {
				-- Tell the language server which version of Lua you're using (most likely LuaJIT in the case of Neovim)
				version = "LuaJIT",
			},
			diagnostics = {
				-- Get the language server to recognize the `vim` global
				globals = { "vim", "hs" },
			},
			workspace = {
				checkThirdParty = false,
				-- Make the server aware of Neovim runtime files
				library = {
					-- vim.api.nvim_get_runtime_file("", true),
					"/Applications/Hammerspoon.app/Contents/Resources/extensions/hs/",
					vim.fn.expand("~/lualib/share/lua/5.4"),
					vim.fn.expand("~/lualib/lib/luarocks/rocks-5.4"),
					"/opt/homebrew/opt/openresty/lualib",
				},
			},
			-- Do not send telemetry data containing a randomized but unique identifier
			telemetry = {
				enable = false,
			},
		},
	},
})

setup_server("gopls", {
	cmd = { "gopls" },
	root_markers = { "go.work", "go.mod", ".git" },
	settings = {
		gopls = {
			-- PAINPOINT
			usePlaceholders = false,
			-- semanticTokens = true,
			experimentalPostfixCompletions = true,
			analyses = {
				unusedparams = true,
				shadow = true,
			},
			-- use gopls build by myself https://github.com/xiantang/tools
			-- staticcheck = true,
			expandWorkspaceToModule = true,
		},
	},
})

-- yamlls: Kubernetes schema completion/validation for manifests matching
-- these globs, plus any YAML buffer with top-level apiVersion + kind (e.g.
-- kustomize patches). Other YAML keeps yamlls' built-in SchemaStore matching.
local function is_k8s_manifest(bufnr)
	local has_api, has_kind = false, false
	for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, 200, false)) do
		has_api = has_api or line:match("^apiVersion:%s*%S") ~= nil
		has_kind = has_kind or line:match("^kind:%s*%S") ~= nil
	end
	return has_api and has_kind
end

local function yamlls_mark_k8s(client, bufnr)
	local path = vim.api.nvim_buf_get_name(bufnr)
	local globs = client.settings.yaml.schemas.kubernetes
	if path == "" or vim.tbl_contains(globs, path) or not is_k8s_manifest(bufnr) then
		return
	end
	table.insert(globs, path)
	client:notify("workspace/didChangeConfiguration", { settings = client.settings })
end

-- Kustomize patches (patches/patchesStrategicMerge entries) are partial
-- manifests: keep the Kubernetes schema for completion, but drop yamlls'
-- "Missing property" errors in them.
local patch_sections = { patches = true, patchesStrategicMerge = true, patchesJson6902 = true }

local function is_kustomize_patch(fname)
	if fname == "" then
		return false
	end
	local stop = vim.fs.root(fname, { ".git" })
	local dir = vim.fs.dirname(fname)
	while dir do
		for _, kname in ipairs({ "kustomization.yaml", "kustomization.yml", "Kustomization" }) do
			local kpath = vim.fs.joinpath(dir, kname)
			local ok, lines = pcall(vim.fn.readfile, kpath)
			if ok and #lines > 0 then
				local rel = fname:sub(#dir + 2)
				local section
				for _, line in ipairs(lines) do
					section = line:match("^([%w_]+):") or section
					if patch_sections[section] then
						local value = line:match("path:%s*['\"]?([^'\"%s#]+)")
							or line:match("^%s*-%s*['\"]?([^'\"%s#:]+)['\"]?%s*$")
						if value and vim.fs.normalize(value):gsub("^%./", "") == rel then
							return true
						end
					end
				end
				break
			end
		end
		if dir == stop then
			break
		end
		local parent = vim.fs.dirname(dir)
		dir = parent ~= dir and parent or nil
	end
	return false
end

setup_server("yamlls", {
	handlers = {
		["textDocument/publishDiagnostics"] = function(err, result, ctx)
			if result and is_kustomize_patch(vim.uri_to_fname(result.uri)) then
				result.diagnostics = vim.tbl_filter(function(d)
					return not d.message:match("^Missing property")
				end, result.diagnostics)
			end
			vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
		end,
	},
	on_attach = function(client, bufnr)
		on_attach(client, bufnr)
		yamlls_mark_k8s(client, bufnr)
		-- New files get apiVersion/kind typed after attach; re-check on save.
		vim.api.nvim_create_autocmd("BufWritePost", {
			buffer = bufnr,
			group = vim.api.nvim_create_augroup("YamllsK8s" .. bufnr, { clear = true }),
			callback = function()
				yamlls_mark_k8s(client, bufnr)
			end,
		})
	end,
	settings = {
		yaml = {
			completion = true,
			validate = true,
			hover = true,
			schemas = {
				kubernetes = {
					"**/k8s/**/*.yaml",
					"**/manifests/**/*.yaml",
					"**/deployment.yaml",
					"**/service.yaml",
				},
			},
		},
	},
})

-- kustomize-ls (~/code/kustomize-ls): Kustomize navigation. Install with
-- `go install ./cmd/kustomize-ls` from that repo.
-- Kustomization files without an extension need a filetype.
vim.filetype.add({ filename = { Kustomization = "yaml" } })

setup_server("kustomize_ls", {
	cmd = { "kustomize-ls" },
	filetypes = { "yaml" },
	-- Kustomization files get every feature. Other YAML files in a git
	-- repository get references and hover ("which kustomizations include this
	-- file?"); the server stays silent on them otherwise.
	root_dir = function(bufnr, on_dir)
		local fname = vim.api.nvim_buf_get_name(bufnr)
		local name = vim.fs.basename(fname)
		local root = vim.fs.root(bufnr, { ".git" })
		if name == "kustomization.yaml" or name == "kustomization.yml" or name == "Kustomization" then
			on_dir(root or vim.fs.dirname(fname))
		elseif root then
			on_dir(root)
		end
	end,
})

-- :KustomizeBuild renders the current kustomization (offline, no plugins)
-- into a read-only split.
vim.api.nvim_create_user_command("KustomizeBuild", function()
	local bufnr = vim.api.nvim_get_current_buf()
	local client = vim.lsp.get_clients({ bufnr = bufnr, name = "kustomize_ls" })[1]
	if not client then
		vim.notify("kustomize_ls is not attached to this buffer", vim.log.levels.WARN)
		return
	end
	local params = { command = "kustomize-ls.build", arguments = { vim.uri_from_bufnr(bufnr) } }
	client:request("workspace/executeCommand", params, function(err, result)
		if err then
			vim.notify(err.message, vim.log.levels.ERROR)
			return
		end
		vim.cmd("vnew")
		local out = vim.api.nvim_get_current_buf()
		vim.bo[out].buftype = "nofile"
		vim.bo[out].bufhidden = "wipe"
		vim.bo[out].swapfile = false
		vim.api.nvim_buf_set_lines(out, 0, -1, false, vim.split(result, "\n", { trimempty = true }))
		vim.bo[out].modifiable = false
		vim.bo[out].filetype = "yaml"
	end, bufnr)
end, { desc = "Render the current kustomization (kustomize build)" })

vim.api.nvim_create_user_command("LspCapabilities", function()
	local curBuf = vim.api.nvim_get_current_buf()
	local clients = vim.lsp.get_active_clients({ bufnr = curBuf })

	for _, client in pairs(clients) do
		if client.name ~= "null-ls" then
			local capAsList = {}
			for key, value in pairs(client.server_capabilities) do
				if value and key:find("Provider") then
					local capability = key:gsub("Provider$", "")
					table.insert(capAsList, "- " .. capability)
				end
			end
			table.sort(capAsList) -- sorts alphabetically
			local msg = "# " .. client.name .. "\n" .. table.concat(capAsList, "\n")
			vim.notify(msg, "trace", {
				on_open = function(win)
					local buf = vim.api.nvim_win_get_buf(win)
					vim.api.nvim_buf_set_option(buf, "filetype", "markdown")
				end,
				timeout = 14000,
			})
			fn.setreg("+", "Capabilities = " .. vim.inspect(client.server_capabilities))
		end
	end
end, {})
