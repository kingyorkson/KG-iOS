function httpJson(url as string, method as string, body as string, headers as object) as object
    out = { ok: false, status: 0, body: "", json: invalid, error: "" }

    req = CreateObject("roUrlTransfer")
    port = CreateObject("roMessagePort")
    req.SetMessagePort(port)
    req.SetUrl(url)
    req.EnablePeerVerification(true)
    req.EnableHostVerification(true)
    req.SetCertificatesFile("common:/certs/ca-bundle.crt")
    req.InitClientCertificates()

    if headers <> invalid then
        for each k in headers
            req.AddHeader(k, headers[k])
        end for
    end if

    started = false
    if method = "GET" then
        started = req.AsyncGetToString()
    else
        req.SetRequest(method)
        started = req.AsyncPostFromString(body)
    end if

    if not started then
        out.error = "request could not start"
        return out
    end if

    msg = wait(15000, port)
    if type(msg) <> "roUrlEvent" then
        req.AsyncCancel()
        out.error = "timeout"
        return out
    end if

    out.status = msg.GetResponseCode()
    out.body = msg.GetString()
    out.ok = (out.status >= 200 and out.status < 300)

    if out.body <> "" then
        parsed = ParseJson(out.body)
        if parsed <> invalid then out.json = parsed
    end if

    if not out.ok then
        out.error = "http " + out.status.ToStr()
        if out.json <> invalid and out.json.message <> invalid then
            out.error = out.json.message
        end if
    end if

    return out
end function
