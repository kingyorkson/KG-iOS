sub init()
    m.store = storeOpen()
    m.top.functionName = "runRequest"
end sub

sub runRequest()
    req = m.top.request
    result = { ok: false, error: "no request" }

    if req <> invalid
        if req.op = "bootstrap" then
            result = apiBootstrap(m.store)
        else if req.op = "rpc" then
            resp = apiRpcRaw(req.fn, req.args, m.store)
            result = { ok: resp.ok, status: resp.status, error: resp.error, data: resp.json }
        end if
    end if

    m.top.response = result
end sub
