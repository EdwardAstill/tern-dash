tern.command({
    id = "open",
    title = "Open weekly planner",
    icon = "calendar",
    run = function(cx)
        if not cx:new_block("tern-dash.week", nil, "tab") then
            cx:toast("error", "Weekly planner is unavailable on this host")
        end
    end,
})
