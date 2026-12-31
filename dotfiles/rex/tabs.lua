local util = require("util")
-- Parse a terminal's reported pwd (OSC 7 file:// URL or plain path).
local function parse_pwd(pwd)
    if type(pwd) ~= "string" or pwd == "" then
        return nil
    end

    if pwd:sub(1, 7) == "file://" then
        local path = pwd:match("^file://[^/]*(/.*)$")

        if not path then
            return nil
        end

        return (path:gsub("%%(%x%x)", function(hex)
            return string.char(tonumber(hex, 16) or 0)
        end))
    end

    return pwd
end

local function focused_cwd(session_id, block_id)
    if not block_id then
        return nil
    end

    local target = { session_id = session_id, block_id = block_id }
    local res = rex.call("com.superlogical.terminal.pwd", target)
    local cwd = res and parse_pwd(res.pwd)

    if cwd then
        return cwd
    end

    local proc = rex.call("com.superlogical.terminal.process", target)

    if not proc then
        return nil
    end

    if proc.foreground and proc.foreground.cwd and proc.foreground.cwd ~= "" then
        return proc.foreground.cwd
    end

    if proc.ancestors then
        for _, ancestor in ipairs(proc.ancestors) do
            if ancestor.cwd and ancestor.cwd ~= "" then
                return ancestor.cwd
            end
        end
    end

    if proc.child and proc.child.cwd and proc.child.cwd ~= "" then
        return proc.child.cwd
    end

    return nil
end

-- Open a new tab directly after the currently active tab instead of at the end
-- of the session.
rex.action({
    name = "new_tab_after_current",
    title = "New Tab After Current",
    category = "Tab",
    run = function(ctx)
        if not ctx.session_id then
            rex.client.queue("client.tab.new")
            return
        end

        local view, err = rex.session.view({})

        if view == nil then
            error(err, 0)
        end

        local current_idx

        if view.windows then
            if ctx.block_id then
                for i, win in ipairs(view.windows) do
                    if win.focused_block_id == ctx.block_id then
                        current_idx = i
                        break
                    end
                end
            end

            if not current_idx and view.active_window_id then
                for i, win in ipairs(view.windows) do
                    if win.window_id == view.active_window_id then
                        current_idx = i
                        break
                    end
                end
            end
        end

        local windows = view.windows or {}
        local current_win = current_idx and windows[current_idx]
        local next_win = current_idx and windows[current_idx + 1]
        local before_window_id = next_win and next_win.window_id or nil
        local active_block_id = current_win and current_win.focused_block_id or nil

        local cwd = focused_cwd(ctx.session_id, ctx.block_id or active_block_id)
        local created, create_err = rex.session.new_window({
            focus = true,
            layout = rex.layout.block({
                flavor = "com.superlogical.terminal.shell",
                options = cwd and { cwd = cwd } or nil,
            }),
        })

        if created == nil then
            error(create_err, 0)
        end

        if before_window_id then
            local _, move_err = rex.session.move_window({
                window_id = created.window_id,
                before_window_id = before_window_id,
            })
            if move_err ~= nil then
                error(move_err, 0)
            end
        end

        -- Wait briefly for Rex.app to apply session_view_changed (~1-2ms locally)
        -- before executing the queued client action; session_view_changed carries
        -- only the revision number, so Rex.app fetches session.view asynchronously.
        rex.exec({ "/bin/sleep", "0.05" })

        if ctx.server then
            util.select_remote(rex, ctx.session_id, created.window_id)
        else
            pcall(rex.client.queue, "session.select", {
                session_id = ctx.session_id,
                window_id = created.window_id,
            })
        end

        return { window_id = created.window_id }
    end,
})

rex.bind("cmd+t", "new_tab_after_current")
