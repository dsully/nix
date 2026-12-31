local util = require("util")

local M = {}

local SHELL = "com.superlogical.terminal.shell"
local DIR = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/rex-archive"
local PATH = DIR .. "/sessions.json"

local function check(value, err)
    if value == nil then
        error(err or "Rex returned nothing", 0)
    end

    return value
end

function M.load()
    local file, err = io.open(PATH, "r")

    if file == nil then
        -- Rex's error code is always 1. Any other failure must not look like an empty archive, or the next save
        -- would overwrite it.
        if err and err:find("no such file", 1, true) then
            return {}
        end

        error(err, 0)
    end

    local text = file:read("*a")
    file:close()

    local ok, decoded = pcall(rex.json.decode, text)

    if not ok or type(decoded) ~= "table" or type(decoded.sessions) ~= "table" then
        error("Cannot read " .. PATH, 0)
    end

    return decoded.sessions
end

local function save(entries)
    -- Resume commands can hold secrets, so only the owner may enter the directory.
    check(rex.exec({ "/bin/mkdir", "-p", "-m", "700", DIR }))

    local text = check(rex.json.encode({ sessions = entries }))
    local tmp = PATH .. ".tmp"
    local file = check(io.open(tmp, "w"))
    local written, write_err = file:write(text)
    local closed, close_err = file:close()

    check(written, write_err)
    check(closed, close_err)
    check(os.rename(tmp, PATH))
end

function M.add(entry)
    local entries = M.load()
    table.insert(entries, 1, entry)
    save(entries)
end

function M.remove(id)
    local kept = {}

    for _, entry in ipairs(M.load()) do
        if entry.id ~= id then
            kept[#kept + 1] = entry
        end
    end

    save(kept)
end

local function fish_quote(argv)
    local words = {}

    for _, arg in ipairs(argv) do
        words[#words + 1] = "'" .. arg:gsub("[\\']", "\\%0") .. "'"
    end

    return table.concat(words, " ")
end

-- Returns the command that brings a terminal's program back (OSC 7577).
local function resume_record(records)
    for _, record in ipairs(records or {}) do
        local trusted = not record.untrusted_reason or record.program == "pi-bolt"

        -- The command is typed into a shell, where a control character acts as a key press.
        if record.chosen and trusted and not table.concat(record.command):find("%c") then
            return record
        end
    end
end

-- Returns what to save for a terminal, and what closing it would lose, if anything.
local function snapshot_terminal(session_id, block_id)
    local function method(name)
        return rex.call("block.method", { session_id = session_id, block_id = block_id, method = name })
    end

    local pwd = method("pwd")
    local process = method("process")
    local resume = method("program_resume_records")
    local status = method("program_status")

    local record = resume_record(resume and resume.records)
    local report = status and status.records and status.records[1]
    local foreground = process and process.foreground
    local idle = foreground and foreground.name == "fish" and not foreground.script

    local saved = {
        cwd = record and record.cwd or util.path_of(pwd and pwd.pwd),
        command = record and record.command,
        title = report and report.msg,
    }

    if report and report.state == "working" then
        return saved, (report.app or "A program") .. " is still working"
    elseif not record and not idle then
        return saved, (foreground and foreground.name or "An unknown program") .. " cannot be resumed"
    end

    return saved
end

local function saved_layout(node, terminals)
    local split = node.split

    if split then
        return {
            direction = split.direction,
            ratio = split.ratio,
            before = saved_layout(split.before, terminals),
            after = saved_layout(split.after, terminals),
        }
    end

    return terminals[node.block_id] or error("A pane is not a terminal, so it cannot be archived", 0)
end

local function restored_layout(node)
    if node.direction then
        return rex.layout[node.direction](node.ratio, restored_layout(node.before), restored_layout(node.after))
    end

    return rex.layout.block({
        flavor = SHELL,
        options = {
            cwd = node.cwd,
            initial_input = node.command and (fish_quote(node.command) .. "\n") or nil,
        },
    })
end

-- Returns the session as an archive entry, and a list of what closing it would lose.
function M.snapshot(session_id)
    local view = check(rex.call("session.view", { session_id = session_id }))
    local list = check(rex.call("session.list_blocks", { session_id = session_id }))
    local terminals, titles, losses = {}, {}, {}

    for _, block in ipairs(list.blocks or {}) do
        if block.creator_name == util.TERMINAL then
            local saved, loss = snapshot_terminal(session_id, block.block_id)
            terminals[block.block_id] = saved
            titles[#titles + 1] = saved.title

            if loss then
                losses[#losses + 1] = view.label .. ": " .. loss
            end
        end
    end

    local entry = {
        id = session_id,
        label = view.label,
        archived_at = os.date("%Y-%m-%d"),
        summary = table.concat(titles, " · "),
        windows = {},
    }

    for _, window in ipairs(view.windows or {}) do
        for _, layer in ipairs(window.layers or {}) do
            if layer.kind == "tiled" and layer.layout then
                entry.windows[#entry.windows + 1] = {
                    -- Rex names an unnamed tab after its ID.
                    label = not window.label:find("^Window %x+$") and window.label or nil,
                    layout = saved_layout(layer.layout, terminals),
                }

                if window.window_id == view.active_window_id then
                    entry.active = #entry.windows
                end
            end
        end
    end

    return entry, losses
end

-- Opens an archive entry as a new session on host, which is rex or a rex.server. Returns its session and active window
-- IDs.
function M.restore(host, entry)
    local windows = {}

    for _, window in ipairs(entry.windows) do
        windows[#windows + 1] = { window_label = window.label, layout = restored_layout(window.layout) }
    end

    local session = check(host.call("session.create", { label = entry.label, initial_windows = windows }))

    local active = (session.initial_windows or {})[entry.active or 1]

    return session.session_id, active and active.window_id
end

local function sorts_before(a, b)
    return a:lower() < b:lower()
end

-- Returns the session that the given one belongs just before in label order, or nil for the end. Follows the last
-- session that sorts earlier, so sessions kept out of order, such as one pinned at the top, stay where they are.
function M.next_in_order(sessions, session_id, label)
    local others = {}

    for _, session in ipairs(sessions) do
        if session.session_id ~= session_id then
            others[#others + 1] = session
        end
    end

    for i = #others, 1, -1 do
        if not sorts_before(label, others[i].label) then
            return others[i + 1] and others[i + 1].session_id
        end
    end

    table.sort(others, function(a, b)
        return sorts_before(a.label, b.label)
    end)

    return others[1] and others[1].session_id
end

-- Calls fn(session_id) attached to the session on host, which Rex requires for reading its blocks and closing it. An
-- action is already attached to its own session.
local function attached(ctx, host, session_id, fn)
    local current = session_id == ctx.session_id

    if not current then
        check(host.call("session.attach", { session_id = session_id }))
    end

    local ok, first, second = pcall(fn, session_id)

    if not current then
        host.call("session.detach", { session_id = session_id })
    end

    if not ok then
        error(first, 0)
    end

    return first, second
end

-- Saves and closes the sessions, after asking if that would end programs that cannot be resumed.
local function archive(ctx, session_ids)
    local entries, losses = {}, {}

    for _, session_id in ipairs(session_ids) do
        local entry, lost = attached(ctx, rex, session_id, M.snapshot)
        entry.server = ctx.server

        -- The session the action runs in closes last.
        table.insert(entries, session_id == ctx.session_id and #entries + 1 or 1, entry)

        for _, loss in ipairs(lost) do
            losses[#losses + 1] = loss
        end
    end

    if #losses > 0 then
        local answer = rex.ui.pick({
            title = "Archiving will end running programs",
            items = {
                { id = "cancel", title = "Cancel" },
                { id = "archive", title = "Archive Anyway", subtitle = table.concat(losses, ", ") },
            },
        })

        if answer ~= "archive" then
            return
        end
    end

    for _, entry in ipairs(entries) do
        M.add(entry)

        local ok, err = pcall(attached, ctx, rex, entry.id, function()
            check(rex.call("session.destroy", { session_id = entry.id }))
        end)

        if not ok then
            M.remove(entry.id)
            error(err, 0)
        end
    end
end

rex.action({
    name = "archive_session",
    title = "Archive This Session",
    keywords = "close hide project save current",
    run = function(ctx, _args)
        archive(ctx, { ctx.session_id })
    end,
})

rex.action({
    name = "archive_sessions",
    title = "Archive Sessions…",
    keywords = "close hide project save multiple",
    run = function(ctx, _args)
        local items = {}

        for _, session in ipairs(check(rex.call("session.list")).sessions or {}) do
            items[#items + 1] = { id = session.session_id, title = session.label }
        end

        archive(ctx, rex.ui.pick({ title = "Archive sessions", items = items, multiple = true }) or {})
    end,
})

rex.action({
    name = "restore_session",
    title = "Restore Session…",
    keywords = "archive open project unarchive",
    run = function(ctx, _args)
        local items, by_id = {}, {}

        for _, entry in ipairs(M.load()) do
            by_id[entry.id] = entry
            items[#items + 1] = {
                id = entry.id,
                title = entry.label,
                subtitle = entry.summary,
                detail = entry.archived_at,
            }
        end

        if #items == 0 then
            error("No archived sessions", 0)
        end

        table.sort(items, function(a, b)
            return sorts_before(a.title, b.title)
        end)

        local entry = by_id[rex.ui.pick({ title = "Restore session", items = items })]

        if entry == nil then
            return
        end

        -- With a remote session focused, rex.call goes to that host and nothing reaches this Mac's server.
        if ctx.server and not entry.server then
            error(entry.label .. " was archived on this Mac. Select a session on this Mac, then restore it.", 0)
        end

        local host = entry.server and rex.server(entry.server) or rex
        local session_id, window_id = M.restore(host, entry)
        M.remove(entry.id)

        attached(ctx, host, session_id, function()
            local sessions = check(host.call("session.list")).sessions or {}
            check(host.call("session.move", {
                session_id = session_id,
                before_session_id = M.next_in_order(sessions, session_id, entry.label),
            }))
        end)

        if entry.server then
            util.select_remote(host, session_id, window_id)
        else
            rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
        end
    end,
})

rex.bind("ctrl+cmd+a", "archive_session")
rex.bind("ctrl+cmd+r", "restore_session")

return M
