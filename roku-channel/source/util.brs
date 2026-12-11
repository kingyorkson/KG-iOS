function pad2(n as integer) as string
    if n < 10 then return "0" + n.ToStr()
    return n.ToStr()
end function

function clockParts() as object
    dt = CreateObject("roDateTime")
    dt.Mark()
    dt.ToLocalTime()
    return {
        h24: dt.GetHours()
        minute: dt.GetMinutes()
        second: dt.GetSeconds()
        weekday: dt.GetWeekday()
        month: dt.GetMonth()
        day: dt.GetDayOfMonth()
        year: dt.GetYear()
    }
end function

function weekdayName(index as integer) as string
    names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    if index < 0 or index > 6 then return ""
    return names[index]
end function

function monthName(index as integer) as string
    names = ["January", "February", "March", "April", "May", "June",
             "July", "August", "September", "October", "November", "December"]
    if index < 1 or index > 12 then return ""
    return names[index - 1]
end function

function hour12(parts as object) as integer
    h = parts.h24 mod 12
    if h = 0 then h = 12
    return h
end function

function ampm(parts as object) as string
    if parts.h24 < 12 then return "AM"
    return "PM"
end function

function fmtBatteryList(battery as dynamic) as string
    if battery = invalid or battery.Count() = 0 then return ""
    lines = []
    for each b in battery
        label = b.label
        if label = invalid then label = b.kind
        suffix = "%"
        marker = ""
        if b.charging = true then marker = " +"
        lines.Push(label + "  " + b.level.ToStr() + suffix + marker)
    end for
    return lines.Join("   ")
end function

function phoneBattery(battery as dynamic) as string
    if battery = invalid then return ""
    for each b in battery
        if b.kind = "phone" then return b.level.ToStr() + "%"
    end for
    return ""
end function

' Supported placeholders:
'   {{time}} {{time.hm}} {{time.hms}} {{time.h12}} {{time.ampm}}
'   {{date}} {{date.short}} {{date.weekday}} {{date.month}} {{date.day}}
'   {{battery.list}} {{group.name}} {{label}}
function substitute(text as string, ctx as object) as string
    if text = invalid or text.Instr(0, "{{") < 0 then return text

    p = ctx.parts
    out = text

    out = out.Replace("{{time.hms}}", pad2(p.h24) + ":" + pad2(p.minute) + ":" + pad2(p.second))
    out = out.Replace("{{time.hm}}", pad2(p.h24) + ":" + pad2(p.minute))
    out = out.Replace("{{time.h12}}", hour12(p).ToStr() + ":" + pad2(p.minute))
    out = out.Replace("{{time.ampm}}", ampm(p))
    out = out.Replace("{{time}}", pad2(p.h24) + ":" + pad2(p.minute))

    out = out.Replace("{{date.weekday}}", weekdayName(p.weekday))
    out = out.Replace("{{date.month}}", monthName(p.month))
    out = out.Replace("{{date.day}}", p.day.ToStr())
    out = out.Replace("{{date.short}}", monthName(p.month).Left(3) + " " + p.day.ToStr())
    out = out.Replace("{{date}}", weekdayName(p.weekday) + ", " + monthName(p.month) + " " + p.day.ToStr())

    out = out.Replace("{{battery.list}}", fmtBatteryList(ctx.battery))
    out = out.Replace("{{battery.phone}}", phoneBattery(ctx.battery))
    out = out.Replace("{{group.name}}", ctx.groupName)
    out = out.Replace("{{label}}", ctx.label)

    return out
end function

function containsTimeToken(text as string) as boolean
    if text = invalid then return false
    return text.Instr(0, "{{time") >= 0 or text.Instr(0, "{{date") >= 0
end function

function hexColor(value as string, fallback as integer) as integer
    if value = invalid or value = "" then return fallback
    v = value
    if v.Left(1) = "#" then v = v.Mid(1)
    if v.Len() <> 6 then return fallback
    r = hexToInt(v.Mid(0, 2))
    g = hexToInt(v.Mid(2, 2))
    b = hexToInt(v.Mid(4, 2))
    if r < 0 or g < 0 or b < 0 then return fallback
    ' Roku colors are 32-bit RGBA (0xRRGGBBAA). Pack/theme hex strings only
    ' carry RGB, so force a fully opaque alpha byte.
    return (r << 24) or (g << 16) or (b << 8) or 255
end function

function hexToInt(pair as string) as integer
    digits = "0123456789abcdef"
    total = 0
    for i = 0 to 1
        ch = pair.Mid(i, 1).ToLower()
        idx = digits.Instr(0, ch)
        if idx < 0 then return -1
        total = total * 16 + idx
    end for
    return total
end function

function clamp(v as float, lo as float, hi as float) as float
    if v < lo then return lo
    if v > hi then return hi
    return v
end function
