' Persistent storage shared by the channel and the screensaver (same registry).

function storeOpen() as object
    return CreateObject("roRegistrySection", "standbysync")
end function

function storeGet(store as object, key as string) as string
    if store.Exists(key) then return store.Read(key)
    return ""
end function

function storeSet(store as object, key as string, value as string) as void
    store.Write(key, value)
    store.Flush()
end function

function storeGetJson(store as object, key as string) as dynamic
    raw = storeGet(store, key)
    if raw = "" then return invalid
    return ParseJson(raw)
end function

function storeSetJson(store as object, key as string, value as dynamic) as void
    if value = invalid then
        store.Delete(key)
        store.Flush()
        return
    end if
    storeSet(store, key, FormatJson(value))
end function
