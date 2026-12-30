local ui = tern.ui
local el = ui.el

local function load(state, cx)
    if state.loading then return end
    state.loading, state.error, state.selected = true, nil, nil
    local ok, err = pcall(tern.process.run, { "bun", "dash.ts" }, { timeout_ms = 4000 }, function(result)
        if state.closed then return end
        state.loading = false
        if result.status == 0 then
            state.plan = tern.json.decode(result.stdout)
        else
            state.error = if result.timed_out then "Bun timed out" else result.stderr
        end
        cx:render()
    end)
    if not ok then state.loading, state.error = false, tostring(err) end
end

local function setDates(state, cx)
    local t = os.date("*t")
    state.today = (t.wday + 5) % 7 + 1
    local monday = t.day - state.today + 1
    t.hour, t.isdst = 12, nil
    state.dates = {}
    for day = 1, 7 do
        t.day = monday + day - 1
        state.dates[day] = os.date("%a %d", os.time(t))
    end
    t.day, t.hour, t.min, t.sec = monday + state.today, 0, 0, 0
    state.midnight = tern.timer((os.time(t) - os.time() + 1) * 1000, function()
        state.day, state.selected = nil, nil
        setDates(state, cx)
        cx:render()
    end)
end

local function button(text, class, action, label)
    return el("button", {
        class = class, text = text, aria = label, title = label,
        actions = { click = action },
    })
end

local function eventButton(state, day, index, event, agenda)
    local selected = state.day == day and state.selected == index
    local text = if agenda then event.time .. "    " .. event.title else event.title
    return button(text, if selected then "td-event selected" else "td-event", `pick={day}:{index}`,
        state.dates[day] .. " · " .. event.time .. " · " .. event.title)
end

local function timetable(state)
    local plan = state.plan
    local axis = {}
    for minute = plan.first, plan.last - 1, 60 do
        table.insert(axis, el("div", { class = "td-hour", text = string.format("%02d:00", minute / 60) }))
    end
    local columns = { el("div", { class = "td-axis" }, axis) }
    for day, events in plan.week do
        local slots, cursor = {}, plan.first
        local function slot(stop, child)
            if stop == cursor then return end
            table.insert(slots, el("div", {
                class = "td-slot", basis = (stop - cursor) / (plan.last - plan.first), shrink = 0,
            }, if child then { child } else nil))
            cursor = stop
        end
        for index, event in events do
            slot(event.start)
            slot(event.finish, eventButton(state, day, index, event, false))
        end
        table.insert(columns, el("div", { class = "td-column" }, { el("div", { class = "td-lane" }, slots) }))
    end
    return el("div", { class = "td-grid" }, columns)
end

local function view(state)
    if state.error then
        return { main = ui.col({ ui.text(state.error), ui.text('Example dash.toml: Monday = [["09:00", "10:00", "Work", "Planning", "Review tasks"]]'), ui.text("Press R to reload.") }) }
    end
    if not state.plan then return { main = ui.col({ ui.text("Reading dash.toml…") }) } end

    local day = state.day or state.today
    local dates = { el("div", { class = "td-axis" }) }
    local picker = {}
    for i, label in state.dates do
        local class = if i == state.today then "td-date today" else "td-date"
        table.insert(dates, el("div", { class = class, text = label }))
        table.insert(picker, button(label, class .. (if i == day then " active" else ""), `date={i}`))
    end
    local items = {}
    for index, event in state.plan.week[day] do
        table.insert(items, eventButton(state, day, index, event, true))
    end
    if #items == 0 then table.insert(items, ui.text("No events")) end
    local body = {
        el("div", { class = "td-week" }, { el("header", { class = "td-dates" }, dates), timetable(state) }),
        el("div", { class = "td-agenda" }, { el("nav", { class = "td-dates" }, picker), el("div", {}, items) }),
    }

    local event = state.plan.week[day][state.selected]
    local layer
    if event then
        layer = ui.col({
            ui.node("overlay", {
                key = "details", head = event.title, size = "sm", modal = true,
                ["end"] = "layer.details.close", actions = { outside = "close" },
            }, {
                ui.button("Close", { key = "close", variant = "quiet", actions = { click = "close" } }),
                ui.text(table.concat({ state.dates[day], event.time, event.category }, " · ")),
                ui.text(event.notes),
            }),
        })
    end
    return { main = ui.col({ el("main", { class = "td-root" }, body) }), layer = layer }
end

tern.block.define("week", {
    font = "sans",
    init = function(cx)
        local state = {}
        setDates(state, cx)
        load(state, cx)
        return state
    end,
    unmount = function(state)
        state.closed = true
        state.midnight:cancel()
    end,
    view = view,
    event = function(state, ev)
        if ev.ev ~= "action" then return end
        if ev.act == "pick" then
            local d, i = string.match(ev.value, "^(%d):(%d+)$")
            state.day, state.selected = tonumber(d), tonumber(i)
        elseif ev.act == "close" then
            state.selected = nil
        elseif ev.act == "date" then
            state.day, state.selected = tonumber(ev.value), nil
        end
    end,
    key = function(state, key, cx)
        local name = key.name
        if name == "r" then load(state, cx)
        elseif name == "escape" then
            state.selected = nil
        elseif name == "left" or name == "right" then
            state.day = ((state.day or state.today) - 1 + (if name == "left" then -1 else 1)) % 7 + 1
            state.selected = nil
        elseif (name == "up" or name == "down") and state.plan then
            state.day = state.day or state.today
            local count = #state.plan.week[state.day]
            if count > 0 then
                state.selected = if name == "up" then ((state.selected or 1) - 2) % count + 1 else (state.selected or 0) % count + 1
            end
        else return false end
    end,
})
