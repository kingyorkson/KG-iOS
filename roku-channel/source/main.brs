' StandbySync — entry point.
' The same package serves as a channel and as a system screensaver.

sub Main(args as dynamic)
    mode = "channel"
    if args <> invalid
        if args.mode <> invalid and args.mode <> "" then mode = args.mode
        if args.screensaver <> invalid then mode = "screensaver"
    end if

    screen = CreateObject("roSGScreen")
    m.port = CreateObject("roMessagePort")
    screen.SetMessagePort(m.port)

    scene = screen.CreateScene("MainScene")
    scene.mode = mode
    scene.observeField("exitRequested", m.port)
    screen.Show()

    while true
        msg = wait(0, m.port)
        if type(msg) = "roSGScreenEvent" and msg.IsScreenClosed() then
            return
        end if
        if type(msg) = "roSGNodeEvent" and msg.GetField() = "exitRequested" and msg.GetData() = true then
            return
        end if
        if mode = "screensaver" and type(msg) = "roInputEvent" then
            return
        end if
    end while
end sub
