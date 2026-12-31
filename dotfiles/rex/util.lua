local M = {}

M.TERMINAL = "com.superlogical.terminal"

function M.find_block(window, block_id)
    for i, layer in ipairs(window.layers or {}) do
        local hit

        local function walk(node)
            if not node or hit then
                return
            end

            if node.block_id == block_id then
                hit = node
            elseif node.split then
                walk(node.split.before)
                walk(node.split.after)
            end
        end

        walk(layer.layout)

        if hit ~= nil then
            return hit, layer, i
        end
    end
end

function M.active_window(view)
    for i, w in ipairs(view.windows or {}) do
        if w.window_id == view.active_window_id then
            return w, i
        end
    end
end

function M.path_of(url)
    if type(url) ~= "string" then
        return nil
    end

    local path = url:match("^file://[^/]*(/.*)$")

    if path == nil then
        return url
    end

    return (path:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16) or 0)
    end))
end

function M.cwd_of(block_id)
    local ok, r = pcall(rex.block.call, M.TERMINAL, "pwd", { block_id = block_id })

    return M.path_of(ok and r and r.pwd)
end

-- Shows a session of another host in the app. rex.client.queue only finds sessions on this Mac's server, so the host
-- asks the app instead, under the client ID that the app has there. Needs Remote Control turned on in the app.
-- https://discord.com/channels/1546797889009881158/1581773106199138305
function M.select_remote(host, session_id, window_id)
    local attached, err = host.call("session.attach", { session_id = session_id })

    if attached == nil then
        error(err, 0)
    end

    local _, perform_err = host.call("client.perform", {
        client_id = attached.client_id,
        action = "session.select",
        args = { session_id = session_id, window_id = window_id },
    })

    if perform_err ~= nil then
        error(perform_err, 0)
    end
end

return M
