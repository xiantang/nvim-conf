return {
	{
		"nvim-tree/nvim-tree.lua",
		version = "*",
		lazy = false,
		dev = true,
		keys = {
			{
				"<Leader>l",
				":NvimTreeFindFile <CR>",
				desc = "smart location",
			},
			{
				"<Leader>t",
				":NvimTreeToggle <CR>",
			},
		},
		dependencies = {
			"nvim-tree/nvim-web-devicons",
		},
		config = function()
			require("nvim-tree").setup({
				bookmarks = {
					persist = true,
				},
			})

			-- Renames in the tree: ask LSP servers that support
			-- workspace/willRenameFiles (e.g. kustomize-ls) for reference updates
			-- before the move, apply them after it, and save the files they touch
			-- unless those had unsaved changes.
			local api = require("nvim-tree.api")
			local pending = {}
			api.events.subscribe("WillRenameNode", function(data)
				local params = {
					files = {
						{ oldUri = vim.uri_from_fname(data.old_name), newUri = vim.uri_from_fname(data.new_name) },
					},
				}
				local results = {}
				for _, client in ipairs(vim.lsp.get_clients()) do
					local ops = vim.tbl_get(client.server_capabilities, "workspace", "fileOperations", "willRename")
					if ops then
						local res = client:request_sync("workspace/willRenameFiles", params, 2000)
						if res and res.result then
							table.insert(results, { edit = res.result, encoding = client.offset_encoding })
						end
					end
				end
				pending[data.old_name] = results
			end)
			api.events.subscribe("NodeRenamed", function(data)
				local results = pending[data.old_name] or {}
				pending[data.old_name] = nil
				-- Edits computed before the move may name files inside a moved folder.
				local function moved(uri)
					local fname = vim.uri_to_fname(uri)
					if fname == data.old_name or vim.startswith(fname, data.old_name .. "/") then
						return vim.uri_from_fname(data.new_name .. fname:sub(#data.old_name + 1)), true
					end
					return uri, false
				end
				for _, r in ipairs(results) do
					local files = {}
					for _, change in ipairs(r.edit.documentChanges or {}) do
						if change.textDocument then
							local uri, was_moved = moved(change.textDocument.uri)
							change.textDocument.uri = uri
							if was_moved then
								change.textDocument.version = nil
							end
							table.insert(files, vim.uri_to_fname(uri))
						end
					end
					if r.edit.changes then
						local changes = {}
						for uri, edits in pairs(r.edit.changes) do
							uri = moved(uri)
							changes[uri] = edits
							table.insert(files, vim.uri_to_fname(uri))
						end
						r.edit.changes = changes
					end
					local clean = {}
					for _, f in ipairs(files) do
						local b = vim.fn.bufnr(f)
						clean[f] = b == -1 or not vim.bo[b].modified
					end
					vim.lsp.util.apply_workspace_edit(r.edit, r.encoding)
					for f, was_clean in pairs(clean) do
						local b = vim.fn.bufnr(f)
						if was_clean and b ~= -1 and vim.bo[b].modified then
							vim.api.nvim_buf_call(b, function()
								vim.cmd("silent noautocmd write")
							end)
						end
					end
				end
			end)

			-- Enable relative line numbers in NvimTree
			vim.api.nvim_create_autocmd("BufWinEnter", {
				pattern = "NvimTree*",
				callback = function()
					vim.opt_local.relativenumber = true
				end,
			})
		end,
	},
}
