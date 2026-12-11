' Supabase access for the Roku. Everything is plain REST; the TV only needs
' POST (auth signup / refresh and RPC calls).

function apiHeaders(token as string) as object
    h = { "apikey": supaKey(), "Content-Type": "application/json" }
    if token <> "" then h["Authorization"] = "Bearer " + token
    return h
end function

function nowEpoch() as integer
    dt = CreateObject("roDateTime")
    return dt.AsSeconds()
end function

function storeToken(store as object, json as object) as string
    token = ""
    if json <> invalid
        if json.access_token <> invalid then token = json.access_token
        if json.refresh_token <> invalid then storeSet(store, "refresh", json.refresh_token)
        if json.expires_in <> invalid then
            storeSet(store, "token_exp", (nowEpoch() + json.expires_in).ToStr())
        else
            storeSet(store, "token_exp", (nowEpoch() + 3000).ToStr())
        end if
        if token <> "" then storeSet(store, "token", token)
    end if
    return token
end function

function apiRefresh(store as object) as string
    refresh = storeGet(store, "refresh")
    if refresh = "" then return ""
    resp = httpJson(supaBase() + "/auth/v1/token?grant_type=refresh_token", "POST",
                    FormatJson({ refresh_token: refresh }), apiHeaders(""))
    if resp.ok then return storeToken(store, resp.json)
    storeSet(store, "token", "")
    storeSet(store, "refresh", "")
    return ""
end function

function apiEnsureToken(store as object) as string
    token = storeGet(store, "token")
    expStr = storeGet(store, "token_exp")
    exp = 0
    if expStr <> "" then exp = expStr.ToInt()
    if token <> "" and exp > (nowEpoch() + 120) then return token
    if token <> "" then
        refreshed = apiRefresh(store)
        if refreshed <> "" then return refreshed
    end if
    resp = httpJson(supaBase() + "/auth/v1/signup", "POST", "{}", apiHeaders(""))
    if resp.ok then return storeToken(store, resp.json)
    return ""
end function

function apiRpcRaw(fn as string, args as object, store as object) as object
    token = apiEnsureToken(store)
    if token = "" then return { ok: false, status: 0, error: "sign-in failed", json: invalid }

    resp = httpJson(supaBase() + "/rest/v1/rpc/" + fn, "POST", FormatJson(args), apiHeaders(token))

    if resp.status = 401 then
        token = apiRefresh(store)
        if token <> "" then
            resp = httpJson(supaBase() + "/rest/v1/rpc/" + fn, "POST", FormatJson(args), apiHeaders(token))
        end if
    end if

    return resp
end function

' ------------------------------------------------------------------ device info

function xmlChildText(root as object, name as string) as string
    for each el in root.GetChildElements()
        if el.GetName() = name then return el.GetText()
    end for
    return ""
end function

function localIP() as string
    ' Roku binds ECP to the LAN interface, not loopback, so ask the device for
    ' its current address before calling /query/device-info from inside the app.
    di = CreateObject("roDeviceInfo")
    addrs = di.GetIPAddrs()
    if addrs <> invalid
        for each key in addrs
            ip = addrs[key]
            if ip <> invalid and ip <> "" and ip.Left(4) <> "127." then return ip
        end for
    end if
    return "127.0.0.1"
end function

function localDeviceInfo() as object
    info = { serial: "", model: "", name: "", ip: localIP() }

    di = CreateObject("roDeviceInfo")
    info.model = di.GetModelDisplayName()
    info.name = di.GetFriendlyName()

    req = CreateObject("roUrlTransfer")
    port = CreateObject("roMessagePort")
    req.SetUrl("http://" + info.ip + ":8060/query/device-info")
    req.SetMessagePort(port)
    req.SetRequest("GET")
    if req.AsyncGetToString() then
        msg = wait(3000, port)
        if type(msg) = "roUrlEvent" then
            xml = CreateObject("roXMLElement")
            if xml.Parse(msg.GetString()) then
                info.serial = xmlChildText(xml, "serial-number")
                friendly = xmlChildText(xml, "friendly-device-name")
                model = xmlChildText(xml, "model-name")
                if friendly <> "" then info.name = friendly
                if model <> "" then info.model = model
            end if
        end if
    end if

    if info.serial = "" then info.serial = di.GetChannelClientId()
    if info.name = "" then info.name = "Roku"

    return info
end function

' ------------------------------------------------------------------ bootstrap

' Sign in, register this device (issuing a pairing code) and fetch its state.
function apiBootstrap(store as object) as object
    info = localDeviceInfo()
    token = apiEnsureToken(store)
    if token = "" then return { ok: false, error: "sign-in failed" }

    reg = apiRpcRaw("register_device", {
        p_platform: "roku"
        p_name: info.name
        p_model: info.model
        p_serial: info.serial
        p_ip: info.ip
        p_firmware: appVersion()
    }, store)

    if not reg.ok then return { ok: false, error: reg.error }

    code = ""
    room = ""
    if reg.json <> invalid and reg.json.Count() > 0
        code = reg.json[0].code
        room = reg.json[0].room_code
    end if

    state = apiRpcRaw("device_state", {}, store)
    if not state.ok then return { ok: false, error: state.error, code: code, room: room }

    storeSet(store, "serial", info.serial)
    return { ok: true, code: code, room: room, state: state.json }
end function
