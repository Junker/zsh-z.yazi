local M = {}

function M:setup(opts)
	opts = opts or {}
	self.db_file = (opts.db_file or "~/.z"):gsub("^~", os.getenv("HOME") or "")
	self.sort = opts.sort == "rank" and "rank" or opts.sort == "frecency" and "frecency" or "time"
	self.no_sort = opts.no_sort ~= false
	self.fzf_opts = opts.fzf_opts or {}
end

---Priority of a db entry according to the chosen mode.
---@param e {path: string, rank: number, time: number}
---@param mode string
---@param now number
---@return number
local function priority(e, mode, now)
	if mode == "rank" then
		return e.rank
	elseif mode == "frecency" then
		-- rank weighted by recency buckets (z.lua-style aging)
		local age = now - e.time
		local w = age < 3600 and 5
			or age < 86400 and 4
			or age < 7 * 86400 and 3
			or age < 30 * 86400 and 2
			or 1
		return e.rank * w
	end
	return e.time
end

function M:entry()
	local db = self.db_file or (os.getenv("HOME") .. "/.z")
	local mode = self.sort or "time"
	local no_sort = self.no_sort ~= false
	local extra = self.fzf_opts or {}

	if not fs.cha(Url(db)) then
		return ya.notify {
			title = "zsh-z",
			content = "Cannot find `" .. db .. "`, check your zsh-z setup.",
			level = "error",
			timeout = 5,
		}
	end

	local entries, err = M.parse_db(db)
	if not entries then
		return ya.notify { title = "zsh-z", content = tostring(err), level = "error", timeout = 5 }
	elseif #entries == 0 then
		return ya.notify {
			title = "zsh-z",
			content = "No directory history found in `" .. db .. "`.",
			level = "warn",
			timeout = 5,
		}
	end

	-- Most important entry first; fzf keeps this order (--no-sort)
	local now = os.time()
	table.sort(entries, function(a, b)
		local pa, pb = priority(a, mode, now), priority(b, mode, now)
		if pa ~= pb then
			return pa > pb
		elseif mode ~= "time" and a.time ~= b.time then
			return a.time > b.time
		end
		return a.rank > b.rank
	end)

	local input = {}
	for _, e in ipairs(entries) do
		input[#input + 1] = e.path
	end

	local permit = ui.hide()
	local target, err = M.run_with(input, no_sort, extra)
	permit:drop()

	if not target then
		ya.notify { title = "zsh-z", content = tostring(err), level = "error", timeout = 5 }
	elseif target ~= "" then
		ya.emit("cd", { target, raw = true })
	end
end

---Parse the zsh-z database: "/path/to/dir|rank|unix_time"
---@param db string
---@return table? entries, Error? err
function M.parse_db(db)
	local output, err = Command("cat"):arg(db):stdout(Command.PIPED):stderr(Command.PIPED):output()
	if not output then
		return nil, Err("Failed to read `%s`, error: %s", db, err)
	elseif not output.status.success then
		return nil, Err("Failed to read `%s`: %s", db, (output.stderr:gsub("^%s*cat:%s*", "")))
	end

	local order, by_path = {}, {}
	for line in output.stdout:gmatch("[^\r\n]+") do
		local path, rank, time = line:match("^(.-)|([%d.]+)|([%d.]+)%s*$")
		if path and path ~= "" then
			local e = { path = path, rank = tonumber(rank) or 0, time = tonumber(time) or 0 }
			local prev = by_path[path]
			if not prev then
				by_path[path] = e
				order[#order + 1] = e
			elseif e.time > prev.time then -- keep the freshest record of a path
				prev.rank, prev.time = e.rank, e.time
			end
		end
	end
	return order, nil
end

---Run fzf over the given paths and return the selected one.
---@param input string[]  paths, ordered by zsh-z priority
---@param no_sort boolean keep the input order (zsh-z priority) in fzf
---@param extra string[]  extra fzf arguments
---@return string?, Error?
function M.run_with(input, no_sort, extra)
	local args = {
		"--bind=ctrl-z:ignore,btab:up,tab:down",
		"--cycle",
		"--keep-right",
		"--layout=reverse",
		"--height=100%",
		"--border",
		"--scrollbar=▌",
		"--info=inline",
		"--prompt=zsh-z> ",
		"--tabstop=1",
		"--exit-0",
	}
	if no_sort then
		-- Fuzzy filtering, but the list keeps the input order:
		-- the most recent match stays on top and is what Enter picks.
		args[#args + 1] = "--no-sort"
	else
		-- Rank by fuzzy score (trailing path components favored),
		-- break score ties by zsh-z priority (input order).
		args[#args + 1] = "--scheme=path"
		args[#args + 1] = "--tiebreak=index,length"
	end
	if ya.target_family() == "unix" then
		args[#args + 1] = "--preview-window=down,30%,sharp"
		if ya.target_os() == "linux" then
			args[#args + 1] = [[--preview=\ls -Cp --color=always --group-directories-first {}]]
		else
			args[#args + 1] = [[--preview=\ls -Cp {}]]
		end
	end
	for _, a in ipairs(extra) do
		args[#args + 1] = a
	end

	local child, err = Command("fzf")
		:arg(args)
		:env("SHELL", "sh")
		:env("CLICOLOR", 1)
		:env("CLICOLOR_FORCE", 1)
		:stdin(Command.PIPED)
		:stdout(Command.PIPED)
		:stderr(Command.PIPED)
		:spawn()
	if not child then
		return nil, Err("Failed to start `fzf`, error: %s", err)
	end

	child:write_all(table.concat(input, "\n") .. "\n")
	child:flush()

	local output, err = child:wait_with_output()
	if not output then
		return nil, Err("Cannot read `fzf` output, error: %s", err)
	elseif not output.status.success and output.status.code ~= 130 then
		return nil, Err("`fzf` exited with code %s: %s", output.status.code, (output.stderr:gsub("^%s*", "")))
	end
	return (output.stdout:gsub("^%s*(.-)%s*$", "%1")), nil
end

return M
