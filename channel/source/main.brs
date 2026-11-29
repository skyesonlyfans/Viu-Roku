' Viu for Roku - entry point.
' Opens the main scene and blocks on its message port. The channel
' exits when the scene sets its appExit field (Back pressed at the
' root screen), which Main() observes on the same port.
sub Main(args as dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("MainScene")
    screen.Show()
    ' The scene asks to exit by setting appExit (Back at the root
    ' screen); that is the channel's only exit path.
    scene.ObserveField("appExit", port)
    if type(args) = "roAssociativeArray" then
        scene.callFunc("handleDeepLink", args)
    end if
    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent" then
            if msg.IsScreenClosed() then return
        else if type(msg) = "roSGNodeEvent" then
            if msg.GetField() = "appExit" and msg.GetData() = true then return
        end if
    end while
end sub
