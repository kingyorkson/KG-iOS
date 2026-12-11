' StandbySync scene. One code path renders both the channel and the screensaver;
' the only differences are chrome and the pairing screen.

sub init()
    print "[StandbySync] MainScene.init"
    m.board = m.top.findNode("board")
    m.chrome = m.top.findNode("chrome")
    m.dynamic = []
    m.state = invalid
    m.code = ""
    m.codeIssued = 0
    m.room = ""
    m.busy = false
    m.started = false
    m.store = storeOpen()

    ' backgroundColor only applies when there is no background image URI, so
    ' clear it explicitly and paint the base colour before the first frame.
    m.top.backgroundURI = ""
    m.top.backgroundColor = &h0B1220FF

    m.timer = CreateObject("roSGNode", "Timer")
    m.timer.duration = 1
    m.timer.repeat = true
    m.timer.observeField("fire", "onTick")
    m.top.appendChild(m.timer)
    m.timer.control = "start"

    m.poller = CreateObject("roSGNode", "Timer")
    m.poller.duration = 10
    m.poller.repeat = true
    m.poller.observeField("fire", "refresh")
    m.top.appendChild(m.poller)
    m.poller.control = "start"

    m.top.observeField("mode", "startup")
    m.top.setFocus(true)
    if m.top.mode <> "" then startup()
end sub

sub startup()
    if m.started then return
    m.started = true
    m.mode = m.top.mode
    if m.mode = "" then m.mode = "channel"
    if m.mode = "screensaver" then m.top.setFocus(true)
    print "[StandbySync] startup mode="; m.mode

    cached = storeGetJson(m.store, "last_state")
    if cached <> invalid then
        renderState(cached)
    else if m.mode = "screensaver" then
        ' Never show an empty screen on the first screensaver launch before the
        ' first network reply arrives.
        renderIdleClock()
    else
        ' Give the channel something on screen immediately, before the first
        ' network round trip finishes.
        renderWaiting()
    end if

    bootstrap()
end sub

' ------------------------------------------------------------------ network

sub bootstrap()
    if m.busy then return
    m.busy = true
    task = CreateObject("roSGNode", "ApiTask")
    task.request = { op: "bootstrap" }
    task.observeField("response", "onBootstrap")
    m.task = task
    m.top.appendChild(task)
    task.control = "RUN"
end sub

sub onBootstrap(evt as object)
    m.busy = false
    if m.task <> invalid then
        m.top.removeChild(m.task)
        m.task = invalid
    end if
    resp = evt.getData()
    if resp = invalid then return

    if not resp.ok then
        print "[StandbySync] bootstrap failed: "; resp.error
        if m.mode <> "screensaver" then showStatus("Can't reach StandbySync — retrying")
        return
    end if

    if resp.code <> invalid then m.code = resp.code
    if resp.room <> invalid then m.room = resp.room
    if m.code <> "" then m.codeIssued = nowEpoch()
    if resp.state <> invalid then
        storeSetJson(m.store, "last_state", resp.state)
        renderState(resp.state)
    end if
end sub

sub refresh()
    if m.busy then return
    if m.mode = "" then return
    ' No code yet, or the code is close to its ten-minute expiry: register
    ' again. While a code is live we only poll, so the number on screen is stable.
    expired = (m.code <> "" and (nowEpoch() - m.codeIssued) > 540)
    if (m.code = "" or expired) and (m.state = invalid or m.state.paired <> true) then
        bootstrap()
        return
    end if
    m.busy = true
    task = CreateObject("roSGNode", "ApiTask")
    task.request = { op: "rpc", fn: "device_state", args: {} }
    task.observeField("response", "onRefresh")
    m.task = task
    m.top.appendChild(task)
    task.control = "RUN"
end sub

sub onRefresh(evt as object)
    m.busy = false
    if m.task <> invalid then
        m.top.removeChild(m.task)
        m.task = invalid
    end if
    resp = evt.getData()
    if resp = invalid then return

    if not resp.ok then
        ' The row can disappear when the owner unpairs from the phone. Register
        ' again so the TV returns to a pairing PIN instead of showing a stale
        ' group that can no longer be updated.
        if resp.error <> invalid and Instr(resp.error, "device not registered") > 0 then
            m.state = invalid
            m.code = ""
            renderWaiting()
            bootstrap()
        end if
        return
    end if

    if resp.data = invalid then return
    storeSetJson(m.store, "last_state", resp.data)
    renderState(resp.data)
end sub

' ------------------------------------------------------------------ rendering

sub renderState(state as object)
    m.board.removeChildren(0)
    m.chrome.removeChildren(0)
    m.dynamic = []

    if state = invalid then return
    m.state = state

    hasGroup = false
    if state.paired = true and state.group <> invalid then hasGroup = true

    if hasGroup then
        theme = state.group.theme
        bg = &h0B1220FF
        if theme <> invalid and theme.bg <> invalid then bg = hexColor(theme.bg, bg)
        m.top.backgroundColor = bg
        renderGroup(state)
        if m.mode <> "screensaver" then showStatus("")
    else
        m.top.backgroundColor = &h0B1220FF
        if m.mode = "screensaver" then
            renderIdleClock()
        else
            renderWaiting()
        end if
    end if
end sub

sub renderGroup(state as object)
    group = state.group
    cells = state.cells
    if cells = invalid then return

    cols = asInt(group.cols, 6)
    rows = asInt(group.rows, 3)
    gap = asInt(group.gap, 12)
    pad = 48.0

    areaW = 1920.0 - (pad * 2)
    areaH = 1080.0 - (pad * 2)
    if m.mode <> "screensaver" then areaH = areaH - 90

    cellW = (areaW - (gap * (cols - 1))) / cols
    cellH = (areaH - (gap * (rows - 1))) / rows

    ctx = { parts: clockParts(), battery: state.battery, groupName: group.name, label: "" }

    for each cell in cells
        if cell.anchor_id = invalid then
            c = asInt(cell.c, 0)
            r = asInt(cell.r, 0)
            sw = asInt(cell.span_w, 1)
            sh = asInt(cell.span_h, 1)
            if c < cols and r < rows then
                x = pad + (c * (cellW + gap))
                y = pad + (r * (cellH + gap))
                w = (cellW * sw) + (gap * (sw - 1))
                h = (cellH * sh) + (gap * (sh - 1))
                renderCell(cell, x, y, w, h, ctx)
            end if
        end if
    end for
end sub

sub renderCell(cell as object, x as float, y as float, w as float, h as float, ctx as object)
    widget = cell.widget
    if widget = invalid then return

    local = { parts: ctx.parts, battery: ctx.battery, groupName: ctx.groupName, label: "" }
    if widget.config <> invalid and widget.config.label <> invalid then
        local.label = widget.config.label
    end if

    if widget.kind <> invalid and widget.kind = "battery" then
        renderBattery(widget, x, y, w, h, local)
        return
    end if
    if widget.widget <> invalid and widget.widget = "battery" then
        renderBattery(widget, x, y, w, h, local)
        return
    end if

    if widget.layers <> invalid then
        renderLayers(widget.layers, x, y, w, h, local)
        return
    end if

    ' Older or hand-written widgets: plain clock fallback.
    if widget.widget <> invalid and widget.widget = "clock" then
        lbl = makeLabel("{{time.hm}}", x, y, w, h, h * 0.5, &hE8EEF8FF, "center", "center", true)
        m.board.appendChild(lbl)
        m.dynamic.Push({ node: lbl, template: "{{time.hm}}", ctx: local })
        return
    end if

    title = "Widget"
    if widget.name <> invalid then title = widget.name
    m.board.appendChild(makeLabel(title, x, y, w, h, h * 0.14, &h8FA3BFFF, "center", "center", false))
end sub

sub renderLayers(layers as object, x as float, y as float, w as float, h as float, ctx as object)
    for each layer in layers
        ltype = layer.type
        lx = x + (asFloat(layer.x, 0) * w)
        ly = y + (asFloat(layer.y, 0) * h)
        lw = asFloat(layer.w, 1) * w
        lh = asFloat(layer.h, 1) * h

        if ltype = "rect" or ltype = "ellipse" or ltype = "line" then
            rect = CreateObject("roSGNode", "Rectangle")
            rect.width = lw
            rect.height = lh
            rect.color = hexColor(layer.fill, &h162033FF)
            rect.translation = [lx, ly]
            m.board.appendChild(rect)
        else if ltype = "text" then
            template = layer.text
            if template = invalid then template = ""
            px = asFloat(layer.size, 0.12) * h
            bold = (layer.weight = "bold" or layer.weight = "semibold")
            lbl = makeLabel(substitute(template, ctx), lx, ly, lw, lh, px,
                             hexColor(layer.color, &hE8EEF8FF),
                             asString(layer.align, "left"),
                             asString(layer.valign, "center"), bold)
            m.board.appendChild(lbl)
            if containsTimeToken(template) then
                m.dynamic.Push({ node: lbl, template: template, ctx: ctx })
            end if
        else if ltype = "image" then
            src = layer.src
            if src <> invalid and src <> "" then
                poster = CreateObject("roSGNode", "Poster")
                poster.uri = src
                poster.width = lw
                poster.height = lh
                poster.translation = [lx, ly]
                poster.loadSync = false
                m.board.appendChild(poster)
            end if
        end if
    end for
end sub

sub renderBattery(widget as object, x as float, y as float, w as float, h as float, ctx as object)
    battery = ctx.battery
    if battery = invalid then battery = []

    title = "Battery"
    if widget.config <> invalid and widget.config.title <> invalid then title = widget.config.title

    m.board.appendChild(makeLabel(title, x + 12, y + 6, w - 24, h * 0.16, h * 0.09, &h8FA3BFFF, "left", "top", false))

    if battery.Count() = 0 then
        m.board.appendChild(makeLabel("No devices on Wi-Fi", x + 12, y + (h * 0.45), w - 24, h * 0.3,
                                      h * 0.1, &h5C6F8AFF, "left", "center", false))
        return
    end if

    rowH = (h * 0.72) / battery.Count()
    top = y + (h * 0.22)

    for i = 0 to battery.Count() - 1
        b = battery[i]
        ry = top + (i * rowH)
        label = b.label
        if label = invalid then label = b.kind
        level = asInt(b.level, 0)
        suffix = "%"
        if b.charging = true then suffix = "% +"

        m.board.appendChild(makeLabel(label, x + 12, ry, (w - 24) * 0.62, rowH * 0.8,
                                      rowH * 0.42, &hE8EEF8FF, "left", "center", false))
        m.board.appendChild(makeLabel(level.ToStr() + suffix, x + (w * 0.55), ry, (w * 0.42) - 12, rowH * 0.8,
                                      rowH * 0.42, &hE8EEF8FF, "right", "center", true))

        barY = ry + (rowH * 0.74)
        barW = (w - 24) * 0.92
        bg = CreateObject("roSGNode", "Rectangle")
        bg.width = barW
        bg.height = rowH * 0.07
        bg.color = &h1D2A3EFF
        bg.translation = [x + 12, barY]
        m.board.appendChild(bg)

        fill = CreateObject("roSGNode", "Rectangle")
        fill.width = barW * (level / 100.0)
        fill.height = rowH * 0.07
        if level > 50 then
            fill.color = &h3DDC97FF
        else if level > 20 then
            fill.color = &hF2C14EFF
        else
            fill.color = &hF26D6DFF
        end if
        fill.translation = [x + 12, barY]
        m.board.appendChild(fill)
    end for
end sub

sub renderWaiting()
    cx = 0.0
    w = 1920.0

    paired = (m.state <> invalid and m.state.paired = true)
    hasCode = (m.code <> "" and not paired)

    m.board.appendChild(makeLabel("StandbySync", cx, 230, w, 90, 78, &hE8EEF8FF, "center", "center", true))

    if paired then
        m.board.appendChild(makeLabel("This TV is paired", cx, 340, w, 50, 40,
                                      &h3DDC97FF, "center", "center", false))
        m.board.appendChild(makeLabel("Choose a Standby Group in the app", cx, 402, w, 40, 30,
                                      &h8FA3BFFF, "center", "center", false))
        m.board.appendChild(makeLabel("Your group will appear here automatically", cx, 520, w, 36, 26,
                                      &h5C6F8AFF, "center", "center", false))
    else if hasCode then
        m.board.appendChild(makeLabel("This TV is ready to pair", cx, 330, w, 44, 34,
                                      &h8FA3BFFF, "center", "center", false))
        m.board.appendChild(makeLabel("On your phone: My Devices → Add device", cx, 384, w, 34, 26,
                                      &h5C6F8AFF, "center", "center", false))
        m.board.appendChild(makeLabel("Pairing request found", cx, 470, w, 40, 30,
                                      &h3DDC97FF, "center", "center", false))
        m.board.appendChild(makeLabel("Enter this PIN on your phone", cx, 520, w, 36, 26,
                                      &h8FA3BFFF, "center", "center", false))
        m.board.appendChild(makeLabel(m.code, cx, 570, w, 150, 130, &hF2C14EFF, "center", "center", true))
        m.board.appendChild(makeLabel("Room " + m.room, cx, 740, w, 40, 28, &h5C6F8AFF, "center", "center", false))
    else
        m.board.appendChild(makeLabel("Connecting to StandbySync…", cx, 520, w, 40, 30,
                                      &h8FA3BFFF, "center", "center", false))
    end if

    m.board.appendChild(makeLabel("standbysync", cx, 1000, w, 30, 22, &h34445CFF, "center", "center", false))
end sub

sub renderIdleClock()
    lbl = makeLabel("{{time.hm}}", 0, 340, 1920, 300, 220, &hE8EEF8FF, "center", "center", true)
    m.board.appendChild(lbl)
    m.dynamic.Push({ node: lbl, template: "{{time.hm}}", ctx: { parts: clockParts(), battery: invalid, groupName: "", label: "" } })
end sub

sub showStatus(text as string)
    m.chrome.removeChildren(0)
    if text = "" then return
    m.chrome.appendChild(makeLabel(text, 0, 1040, 1920, 30, 20, &h5C6F8AFF, "center", "center", false))
end sub

sub onTick()
    if m.dynamic = invalid then return
    for each d in m.dynamic
        ctx = d.ctx
        ctx.parts = clockParts()
        if m.state <> invalid and m.state.battery <> invalid then ctx.battery = m.state.battery
        d.node.text = substitute(d.template, ctx)
    end for
end sub

' Any remote key leaves the system screensaver. In the channel view the event
' is left to the normal scene navigation.
function onKeyEvent(key as string, press as boolean) as boolean
    if m.top.mode = "screensaver" then
        if press then m.top.exitRequested = true
        return true
    end if
    return false
end function

' ------------------------------------------------------------------ widgets

function makeLabel(text as string, x as float, y as float, w as float, h as float, px as float,
                   color as integer, hAlign as string, vAlign as string, bold as boolean) as object
    lbl = CreateObject("roSGNode", "Label")
    lbl.text = text
    lbl.width = w
    lbl.height = h
    lbl.wrap = true
    lbl.color = color
    if bold then
        lbl.font = "font:LargeBoldSystemFont"
    else
        lbl.font = "font:MediumSystemFont"
    end if
    lbl.horizAlign = hAlign
    lbl.vertAlign = vAlign
    lbl.translation = [x, y]

    base = 42.0
    if bold then base = 60.0
    s = px / base
    if s < 0.3 then s = 0.3
    if s > 4.0 then s = 4.0
    if s < 0.97 or s > 1.03 then
        lbl.scaleRotateCenter = [w / 2, h / 2]
        lbl.scale = [s, s]
        lbl.translation = [x + ((w / 2) * (1 - s)), y + ((h / 2) * (1 - s))]
    end if
    return lbl
end function

function asInt(v as dynamic, d as integer) as integer
    if v = invalid then return d
    if type(v) = "roInt" or type(v) = "Integer" or type(v) = "LongInteger" then return v
    if type(v) = "roFloat" or type(v) = "Float" or type(v) = "Double" then return int(v)
    s = v.ToStr()
    if s = "" then return d
    return s.ToInt()
end function

function asFloat(v as dynamic, d as float) as float
    if v = invalid then return d
    if type(v) = "roFloat" or type(v) = "Float" or type(v) = "Double" then return v
    if type(v) = "Integer" or type(v) = "roInt" then return v * 1.0
    s = v.ToStr()
    if s = "" then return d
    return s.ToFloat()
end function

function asString(v as dynamic, d as string) as string
    if v = invalid then return d
    s = v.ToStr()
    if s = "" then return d
    return s
end function
