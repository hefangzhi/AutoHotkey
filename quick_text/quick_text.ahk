#Requires AutoHotkey v2.0
#SingleInstance Force

configFile := A_ScriptDir "\config.ini"
wheelMode := IniRead(configFile, "Taskbar", "WheelMode", "window")
wheelDelay := IniRead(configFile, "Taskbar", "WheelDelay", 30)
if !IsInteger(wheelDelay) || wheelDelay < 0 {
    wheelDelay := 30
}
textSlots := Map()
LoadTextSlots()

CoordMode("Mouse", "Screen")
CoordMode("Caret", "Screen")
StartInputWatch()

ToolTip("Quick Text 已启动")
SetTimer(ToolTip, -1000)

~*LShift Up::QueueInputCheck()
~*RShift Up::QueueInputCheck()

#q::
{
    SendInput("^#{Left}")
    ToolTip("✅ 已切换到左侧桌面")
    SetTimer(ToolTip, -1500)
}

#w::
{
    SendInput("^#{Right}")
    ToolTip("✅ 已切换到右侧桌面")
    SetTimer(ToolTip, -1500)
}

^!WheelUp::AdjustOpacity(WinExist("A"), 10)
^!WheelDown::AdjustOpacity(WinExist("A"), -10)
^!MButton::AdjustOpacity(WinExist("A"), 0)

AdjustOpacity(target, step, *)
{
    if !target || !WinExist(target) {
        return
    }

    try {
        if WinGetClass(target) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$" {
            return
        }

        alpha := WinGetTransparent(target)
        percent := 100
        if step != 0 {
            if alpha != "" {
                percent := Round(alpha * 100 / 255)
            }
            percent := Max(20, Min(100, percent + step))
        }

        if percent < 100 {
            WinSetTransparent(Round(percent * 255 / 100), target)
        } else if alpha != "" {
            WinSetTransparent(255, target)
            WinSetTransparent("Off", target)
        }

        ToolTip("不透明度 " percent "%")
        SetTimer(ToolTip, -1000)
    } catch Error {
        ToolTip("无法调整该窗口的不透明度")
        SetTimer(ToolTip, -1200)
    }
}

^!z::
{
    KeyWait("z")
    ToggleChatGPT(WinExist("A"))
}

^!Space::
{
    target := WinExist("A")
    KeyWait("Space")
    ShowQuickMenu(target)
}

ShowQuickMenu(target)
{
    popup := Menu()
    AddPathItems(popup)
    popup.Add()

    texts := Menu()
    shortcuts := Menu()
    hasTexts := false
    for digit, item in textSlots {
        if !item.enabled {
            continue
        }
        hasTexts := true
        caption := StrReplace(item.name, "&", "&&") "`tCtrl+Alt+" digit
        texts.Add(caption, InsertText.Bind(target, item.content))
        shortcuts.Add(caption, InsertText.Bind(target, item.content))
    }
    if hasTexts {
        texts.Add()
        shortcuts.Add()
    }
    texts.Add("管理快捷文本…", ManageTexts)
    popup.Add("快捷文本", texts)

    shortcuts.Add("切换 ChatGPT 主窗口`tCtrl+Alt+Z", ToggleChatGPT.Bind(target))
    shortcuts.Add()
    shortcuts.Add("切换到上一项`tAlt+滚轮向上", (*) => CycleWindows(-1))
    shortcuts.Add("切换到下一项`tAlt+滚轮向下", (*) => CycleWindows(1))
    shortcuts.Add("增加不透明度`tCtrl+Alt+滚轮向上", AdjustOpacity.Bind(target, 10))
    shortcuts.Add("降低不透明度`tCtrl+Alt+滚轮向下", AdjustOpacity.Bind(target, -10))
    shortcuts.Add("恢复不透明`tCtrl+Alt+鼠标中键", AdjustOpacity.Bind(target, 0))
    modes := Menu()
    modes.Add("按应用切换", SetWheelMode.Bind("app"))
    modes.Add("按窗口切换", SetWheelMode.Bind("window"))
    modes.Check(wheelMode = "app" ? "按应用切换" : "按窗口切换")
    popup.Add("任务栏滚轮", modes)
    popup.Add("快捷键备忘", shortcuts)
    popup.Add()
    popup.Add("打开脚本目录", (*) => Run(A_ScriptDir))
    popup.Add("重新加载", (*) => Reload())
    popup.Show()
}

LoadTextSlots()
{
    defaults := Map(
        "1", ["单行 gitignore", "// gitignore"],
        "2", ["多行 gitignore", "// gitignore-start`n/*`n`n*/`n// gitignore-end"],
        "3", ["使用 gitignoreline 添加注释", "使用 gitignoreline 添加注释"])
    for digit in StrSplit("1234567890") {
        section := "Text" digit
        if defaults.Has(digit) && IniRead(configFile, section, "Enabled", "") = "" {
            SaveTextSlot(digit, defaults[digit][1], defaults[digit][2], true)
            continue
        }
        name := IniRead(configFile, section, "Name", "")
        content := IniRead(configFile, section, "Content", "")
        ; 两端的竖线保留首尾空格，先还原换行再还原百分号。
        if SubStr(content, 1, 1) = "|" && SubStr(content, -1) = "|" {
            content := SubStr(content, 2, -1)
            content := StrReplace(StrReplace(content, "%0A", "`n", true), "%25", "%")
        }
        enabled := IniRead(configFile, section, "Enabled", 0) = 1
        ApplyTextSlot(digit, name, content, enabled)
    }
}

ApplyTextSlot(digit, name, content, enabled)
{
    enabled := enabled && name != "" && content != ""
    if enabled {
        Hotkey("^!" digit, (*) => SendText(content), "On")
    } else if textSlots.Has(digit) && textSlots[digit].enabled {
        Hotkey("^!" digit, "Off")
    }
    textSlots[digit] := {name: name, content: content, enabled: enabled}
}

SaveTextSlot(digit, name, content, enabled)
{
    content := StrReplace(content, "`r`n", "`n")
    encoded := StrReplace(StrReplace(content, "%", "%25"), "`n", "%0A")
    if StrLen(encoded) > 32000 {
        throw ValueError("文本过长，请缩短后再保存。")
    }
    ; 保留禁用标记，删除默认条目后重启也不会重新生成。
    section := "Enabled=" Integer(enabled) "`nName=" Chr(34) name Chr(34) "`nContent=|" encoded "|"
    IniWrite(section, configFile, "Text" digit)
    ApplyTextSlot(digit, name, content, enabled)
}

ManageTexts(*)
{
    static editor := 0
    if editor {
        editor.Show()
        return
    }
    editor := Gui(, "快捷文本管理")
    editor.SetFont("s10", "Microsoft YaHei UI")
    editor.AddText("xm y16", "快捷键    Ctrl + Alt +")
    slot := editor.AddDropDownList("x+10 yp-3 w85 Choose1", StrSplit("1234567890"))
    editor.AddText("xm y+15", "名称")
    titleBox := editor.AddEdit("xm w450 Limit80")
    editor.AddText("xm y+12", "文本内容")
    body := editor.AddEdit("xm w450 r9 Multi WantReturn")
    active := editor.AddCheckbox("xm y+12", "启用该快捷键")
    editor.AddButton("xm y+16 w90", "删除").OnEvent("Click", RemoveSlot)
    editor.AddButton("x+170 w90", "保存").OnEvent("Click", SaveSlot)
    editor.AddButton("x+10 w90", "取消").OnEvent("Click", CloseEditor)
    editor.OnEvent("Close", CloseEditor)
    editor.OnEvent("Escape", CloseEditor)
    slot.OnEvent("Change", SelectSlot)
    SelectSlot()
    editor.Show()

    SelectSlot(*)
    {
        item := textSlots[slot.Text]
        titleBox.Value := item.name
        body.Value := item.content
        active.Value := item.content = "" || item.enabled
    }

    CloseEditor(*)
    {
        editor.Destroy()
        editor := 0
    }

    SaveSlot(*)
    {
        name := Trim(titleBox.Value, " `t")
        if name = "" || body.Value = "" {
            MsgBox("请填写名称和文本内容。", "快捷文本", "Owner" editor.Hwnd)
            return
        }
        CommitSlot(name, body.Value, active.Value)
    }

    RemoveSlot(*)
    {
        if MsgBox("删除 Ctrl + Alt + " slot.Text " 的快捷文本？", "快捷文本",
            "YesNo Default2 Owner" editor.Hwnd) = "Yes" {
            CommitSlot("", "", false)
        }
    }

    CommitSlot(name, content, enabled)
    {
        try {
            SaveTextSlot(slot.Text, name, content, enabled)
            CloseEditor()
        } catch Error as err {
            MsgBox("保存失败。`n" err.Message, "快捷文本", "Iconx Owner" editor.Hwnd)
        }
    }
}


InsertText(target, content, *)
{
    ; 原窗口已关闭或未能恢复焦点时，避免把文字发到其他窗口。
    if !target || !WinExist(target) {
        return
    }

    try {
        WinActivate(target)
        if WinWaitActive(target, , 1) && WinActive(target) {
            SendText(content)
        }
    } catch TargetError {
        return
    }
}

ToggleChatGPT(target, *)
{
    SetTitleMatchMode(3)
    hwnd := WinExist("ChatGPT ahk_class Chrome_WidgetWin_1 ahk_exe ChatGPT.exe")

    if !hwnd {
        ; Launch ChatGPT or reopen it from the system tray.
        Run("explorer.exe shell:AppsFolder\OpenAI.Codex_2p2nqsd0c76g0!App")
        return
    }

    if target = hwnd {
        WinMinimize(hwnd)
        return
    }

    if WinGetMinMax(hwnd) = -1 {
        WinRestore(hwnd)
    }
    WinActivate(hwnd)
}

AddPathItems(popup)
{
    removeMenu := Menu()
    entries := ReadPaths()
    if entries.Count {
        opened := ExplorerFolders()
        for key, folder in entries {
            label := StrReplace(folder, "&", "&&")
            path := RTrim(folder, "\")
            if opened.Has(path) {
                popup.Add(label "`t已打开", CloseFolder.Bind(folder, opened[path]))
            } else {
                popup.Add(label, OpenFolder.Bind(folder))
            }
            removeMenu.Add(label, RemovePath.Bind(key, folder))
        }
        popup.Add()
    }
    popup.Add("添加路径…", AddPath)
    if entries.Count {
        popup.Add("删除路径", removeMenu)
    }
}

ExplorerFolders()
{
    opened := Map()
    opened.CaseSense := "Off"
    try {
        for window in ComObject("Shell.Application").Windows {
            ; 跳过正在关闭或尚未加载完成的窗口。
            try {
                if WinGetClass(window.HWND) = "CabinetWClass" {
                    path := RTrim(window.Document.Folder.Self.Path, "\")
                    if !opened.Has(path) {
                        opened[path] := window
                    }
                }
            }
        }
    }
    return opened
}

CloseFolder(folder, window, *)
{
    try {
        hwnd := window.HWND
        ; 通过 IShellBrowser.GetWindow 获取目标标签页句柄。
        iid := "{000214E2-0000-0000-C000-000000000046}"
        browser := ComObjQuery(window, iid, iid)
        ComCall(3, browser, "Ptr*", &tab := 0)
        if !tab || !DllCall("IsChild", "Ptr", hwnd, "Ptr", tab) {
            return
        }

        WinActivate(hwnd)
        if !WinWaitActive(hwnd, , 1) {
            return
        }

        ; 只在对应窗口内切换，确认当前标签和路径后才发送关闭快捷键。
        tabCount := 0
        for control in WinGetControls(hwnd) {
            if InStr(control, "ShellTabWindowClass") = 1 {
                tabCount += 1
            }
        }
        Loop tabCount {
            current := ControlGetHwnd("ShellTabWindowClass1", hwnd)
            if current = tab {
                if RTrim(window.Document.Folder.Self.Path, "\") = RTrim(folder, "\")
                    && ControlGetHwnd("ShellTabWindowClass1", hwnd) = tab && WinActive(hwnd) {
                    SendInput("^w")
                    return
                }
                break
            }
            if !WinActive(hwnd) || A_Index = tabCount {
                break
            }
            SendInput("^{Tab}")
            Loop 20 {
                Sleep(25)
                if ControlGetHwnd("ShellTabWindowClass1", hwnd) != current {
                    break
                }
            }
        }
    } catch Error {
        ; 资源管理器可能在菜单打开后关闭或切换了目录。
    }
    MsgBox("无法确认目标标签页，请重新打开菜单。`n" folder, "关闭路径", "Icon!")
}

ReadPaths()
{
    entries := Map()
    for line in StrSplit(IniRead(configFile, "Paths", , ""), "`n", "`r") {
        pair := StrSplit(line, "=", , 2)
        if pair.Length = 2 && pair[1] != "" && pair[2] != "" {
            entries[pair[1]] := pair[2]
        }
    }
    return entries
}

AddPath(*)
{
    folder := DirSelect(, 0, "选择要加入快捷菜单的文件夹")
    if !folder {
        return
    }

    entries := ReadPaths()
    for key, saved in entries {
        if RTrim(saved, "\") = RTrim(folder, "\") {
            MsgBox("该路径已在菜单中。", "添加路径")
            return
        }
    }

    index := 1
    while entries.Has("Folder" index) {
        index += 1
    }
    try {
        IniWrite(folder, configFile, "Paths", "Folder" index)
    } catch OSError as err {
        MsgBox("无法保存路径。`n" err.Message, "添加路径", "Iconx")
    }
}

RemovePath(key, folder, *)
{
    if MsgBox("仅从快捷菜单移除此路径？`n`n" folder, "删除路径", "YesNo Default2") != "Yes" {
        return
    }

    try {
        if IniRead(configFile, "Paths", key, "") = folder {
            IniDelete(configFile, "Paths", key)
        }
    } catch OSError as err {
        MsgBox("无法移除路径。`n" err.Message, "删除路径", "Iconx")
    }
}

OpenFolder(folder, *)
{
    if !DirExist(folder) {
        MsgBox("文件夹不存在或无法访问。`n" folder, "打开路径", "Icon!")
        return
    }
    try {
        Run('explorer.exe "' folder '"')
    } catch OSError as err {
        MsgBox("无法打开文件夹。`n" err.Message, "打开路径", "Iconx")
    }
}

; 第一个热键线程等待停滚，第二个线程只累加滚动量。
#MaxThreadsPerHotkey 2
!WheelUp::QueueWheel(-1)
!WheelDown::QueueWheel(1)

#HotIf OverTaskbar()
WheelUp::QueueWheel(-1)
WheelDown::QueueWheel(1)
#HotIf
#MaxThreadsPerHotkey 1

OverTaskbar()
{
    MouseGetPos(&x, &y, &hwnd)
    try {
        if !hwnd || !(WinGetClass(hwnd) ~= "^Shell_(Secondary)?TrayWnd$") {
            return false
        }
        return TaskbarItem(x, y) ~= "^(Taskbar\.|ToggleButton$)"
    }
    return false
}

; UI Automation 的 ElementFromPoint 和 CurrentClassName 区分 Win11 任务栏控件。
TaskbarItem(x, y)
{
    static uia := ComObject("{FF48DBA4-60EF-4201-AA87-54103EEF594E}", "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}")
    point := (y << 32) | (x & 0xFFFFFFFF)
    ComCall(7, uia, "Int64", point, "Ptr*", &element := 0)
    if !element {
        return ""
    }
    try {
        ComCall(30, element, "Ptr*", &name := 0)
        if !name {
            return ""
        }
        try {
            return StrGet(name, "UTF-16")
        } finally {
            DllCall("OleAut32\SysFreeString", "Ptr", name)
        }
    } finally {
        ObjRelease(element)
    }
}

SetWheelMode(mode, *)
{
    global wheelMode
    try {
        IniWrite(mode, configFile, "Taskbar", "WheelMode")
        wheelMode := mode
    } catch OSError as err {
        MsgBox("无法保存切换模式。`n" err.Message, "任务栏滚轮", "Iconx")
    }
}

QueueWheel(direction)
{
    static waiting := false, total := 0, origin := 0, lastTick := 0
    Critical("On")
    MouseGetPos(&x, &y)
    screen := DllCall("MonitorFromPoint", "Int64", (y << 32) | (x & 0xFFFFFFFF), "UInt", 2, "Ptr")
    if origin != screen {
        origin := screen
        total := 0
    }
    ; A_EventInfo 是滚轮增量，方向由热键决定。标准一格为 120 个单位。
    total += direction * A_EventInfo
    lastTick := DllCall("GetTickCount64", "UInt64")
    if waiting {
        return
    }

    waiting := true
    try {
        while wheelDelay > 0 {
            remaining := wheelDelay - (DllCall("GetTickCount64", "UInt64") - lastTick)
            if remaining <= 0 {
                break
            }
            Critical("Off")
            Sleep(remaining)
            Critical("On")
        }
        ; 正反方向都向零取整，保留不足一格的余量。
        remainder := Mod(total, 120)
        steps := (total - remainder) // 120
        total := remainder
        if steps {
            CycleWindows(steps, origin)
        }
    } finally {
        waiting := false
    }
}

CycleWindows(steps, screen := 0)
{
    static states := Map()
    Critical("On")
    if !screen {
        MouseGetPos(&x, &y)
        screen := DllCall("MonitorFromPoint", "Int64", (y << 32) | (x & 0xFFFFFFFF), "UInt", 2, "Ptr")
    }

    primary := WinExist("ahk_class Shell_TrayWnd")
    bar := primary
    secondaryBars := WinGetList("ahk_class Shell_SecondaryTrayWnd")
    for secondary in secondaryBars {
        if screen = DllCall("MonitorFromWindow", "Ptr", secondary, "UInt", 2, "Ptr") {
            bar := secondary
            break
        }
    }
    if !bar {
        return
    }
    if !states.Has(bar) || states[bar].mode != wheelMode {
        states[bar] := {mode: wheelMode, previous: [], last: 0, source: 0, tick: 0}
    }
    state := states[bar]
    active := WinExist("A")
    try {
        ; 所有任务栏、主屏加所在屏、仅所在屏三种显示方式。
        layout := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced",
            "MMTaskbarMode", 0)
        localOnly := secondaryBars.Length && (layout = 2 || (layout = 1 && bar != primary))
        monitor := localOnly ? DllCall("MonitorFromWindow", "Ptr", bar, "UInt", 2, "Ptr") : 0
        windows := TaskbarWindows(TaskbarIds(bar), SwitchableWindows(monitor), active, wheelMode, state)
    } catch Error {
        return
    }

    ; 切换尚未完成时沿用上次目标，手动激活其他应用时以实际前台为准。
    index := 0
    lastIndex := 0
    for pos, hwnd in windows {
        if hwnd = active {
            index := pos
        }
        if hwnd = state.last {
            lastIndex := pos
        }
    }
    if lastIndex && (!index || (active = state.source && A_TickCount - state.tick < 250)) {
        index := lastIndex
    }
    if !windows.Length {
        return
    }
    direction := steps > 0 ? 1 : -1
    if !index {
        index := direction > 0 ? 0 : 1
    }
    ; 先跳过中间窗口。仅在目标窗口已关闭时才沿原方向继续找。
    index += Mod(steps, windows.Length) - direction
    Loop windows.Length {
        index := Mod(index - 1 + direction + windows.Length, windows.Length) + 1
        hwnd := windows[index]
        if !WinExist(hwnd) {
            continue
        }
        try {
            if hwnd != active {
                if WinGetMinMax(hwnd) = -1 {
                    WinRestore(hwnd)
                }
                WinActivate(hwnd)
            }
            state.source := WinActive(hwnd) ? 0 : active
            state.last := hwnd
            state.tick := A_TickCount
            return
        }
    }
}

; UIA 枚举顺序未必等于屏幕顺序，按按钮左边界排序，保留副屏负坐标。

TaskbarIds(bar)
{
    static uia := ComObject("{FF48DBA4-60EF-4201-AA87-54103EEF594E}", "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}")
    ComCall(6, uia, "Ptr", bar, "Ptr*", &ptr := 0)
    root := ComValue(13, ptr)
    ComCall(21, uia, "Ptr*", &ptr := 0)
    condition := ComValue(13, ptr)
    ComCall(6, root, "Int", 4, "Ptr", ComObjValue(condition), "Ptr*", &ptr := 0)
    elements := ComValue(13, ptr)
    ComCall(3, elements, "Int*", &count := 0)
    ids := Map()
    ids.CaseSense := "Off"
    buttons := []
    ids.order := []
    Loop count {
        ComCall(4, elements, "Int", A_Index - 1, "Ptr*", &ptr := 0)
        item := ComValue(13, ptr)
        ComCall(29, item, "Ptr*", &name := 0)
        if !name {
            continue
        }
        try {
            if RegExMatch(StrGet(name, "UTF-16"), "i)^Appid:\s*(.+)$", &match) {
                rect := Buffer(16, 0)
                ComCall(43, item, "Ptr", rect)
                left := NumGet(rect, 0, "Int")
                if NumGet(rect, 8, "Int") <= left {
                    continue
                }
                pos := buttons.Length + 1
                while pos > 1 && buttons[pos - 1].x > left {
                    pos -= 1
                }
                buttons.InsertAt(pos, {x: left, id: match[1]})
            }
        } finally {
            DllCall("OleAut32\SysFreeString", "Ptr", name)
        }
    }
    for button in buttons {
        if !ids.Has(button.id) {
            ids.order.Push(button.id)
            ids[button.id] := []
        }
    }
    return ids
}

TaskbarWindows(ids, windows, active, mode, state)
{
    for hwnd in windows {
        try {
            id := TaskbarId(hwnd, ids)
            if id != "" {
                ids[id].Push(hwnd)
            }
        }
    }

    ; 激活会改变窗口层叠顺序，保留组内已有顺序，新增窗口排在末尾。
    result := []
    for id in ids.order {
        group := ids[id]
        if !group.Length {
            continue
        }
        if mode = "app" {
            target := group[1]
            for hwnd in group {
                if hwnd = active {
                    target := active
                    break
                }
            }
            result.Push(target)
            continue
        }
        for old in state.previous {
            for pos, hwnd in group {
                if hwnd = old {
                    result.Push(group.RemoveAt(pos))
                    break
                }
            }
        }
        result.Push(group*)
    }
    if mode = "window" {
        state.previous := result
    }
    return result
}

TaskbarId(hwnd, ids)
{
    path := WinGetProcessPath(hwnd)
    if ids.Has(path) {
        return path
    }
    if WinGetClass(hwnd) = "CabinetWClass" && ids.Has("Microsoft.Windows.Explorer") {
        return "Microsoft.Windows.Explorer"
    }
    id := WindowAppId(hwnd)
    if id != "" && ids.Has(id) {
        return id
    }
    process := DllCall("OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", WinGetPID(hwnd), "Ptr")
    if process {
        try {
            buf := Buffer(512)
            if !DllCall("GetApplicationUserModelId", "Ptr", process, "UInt*", &size := 256, "Ptr", buf) {
                id := StrGet(buf, "UTF-16")
                if ids.Has(id) {
                    return id
                }
            }
        } finally {
            DllCall("CloseHandle", "Ptr", process)
        }
    }
    SplitPath(path, , , , &base)
    ; 部分桌面应用未在窗口上公开 AppUserModelID。
    static aliases := Map("code", "Microsoft.VisualStudioCode", "feishu", "com.electron.Feishu",
        "obsidian", "md.obsidian", "zcode", "dev.zcode.app")
    base := StrLower(base)
    if aliases.Has(base) && ids.Has(aliases[base]) {
        return aliases[base]
    }
    if ids.Has(base) {
        return base
    }
    for id in ids.order {
        if InStr(id, base ".") = 1 || InStr("." id ".", "." base ".") {
            return id
        }
    }
    return ""
}

; 读取窗口单独设置的 AppUserModelID。
WindowAppId(hwnd)
{
    static iid := Buffer(16), key := Buffer(20)
    static init := InitPropertyKey()
    InitPropertyKey()
    {
        DllCall("ole32\CLSIDFromString", "Str", "{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}", "Ptr", iid)
        DllCall("ole32\CLSIDFromString", "Str", "{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}", "Ptr", key)
        NumPut("UInt", 5, key, 16)
        return true
    }
    if DllCall("shell32\SHGetPropertyStoreForWindow", "Ptr", hwnd, "Ptr", iid, "Ptr*", &ptr := 0) {
        return ""
    }
    props := ComValue(13, ptr)
    value := Buffer(24, 0)
    try {
        ComCall(5, props, "Ptr", key, "Ptr", value)
        return NumGet(value, "UShort") = 31 ? StrGet(NumGet(value, 8, "Ptr"), "UTF-16") : ""
    } finally {
        DllCall("ole32\PropVariantClear", "Ptr", value)
    }
}


SwitchableWindows(monitor := 0)
{
    windows := []
    for hwnd in WinGetList() {
        try {
            if monitor && monitor != DllCall("MonitorFromWindow", "Ptr", hwnd, "UInt", 2, "Ptr") {
                continue
            }
            style := WinGetExStyle(hwnd)
            if style & 0x08000080 || !WinGetTitle(hwnd)
                || WinGetClass(hwnd) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$" {
                continue
            }
            if !(style & 0x40000) && DllCall("GetWindow", "Ptr", hwnd, "UInt", 4, "Ptr") {
                continue
            }
            ; 跳过其他虚拟桌面上的隐藏窗口。
            DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "UInt*", &cloaked := 0, "UInt", 4)
            if !cloaked {
                windows.Push(hwnd)
            }
        }
    }
    return windows
}

StartInputWatch()
{
    callback := CallbackCreate(QueueInputCheck, "", 7)
    hooks := []
    OnExit(StopInputWatch.Bind(hooks, callback))

    ; 前台窗口切换、控件焦点变化。跳过脚本自己的提示窗口。
    for eventId in [0x0003, 0x8005] {
        hook := DllCall("user32\SetWinEventHook", "UInt", eventId, "UInt", eventId,
            "Ptr", 0, "Ptr", callback, "UInt", 0, "UInt", 0, "UInt", 2, "Ptr")
        if !hook {
            throw OSError()
        }
        hooks.Push(hook)
    }
    CheckInputMode()
}

StopInputWatch(hooks, callback, *)
{
    for hook in hooks {
        DllCall("user32\UnhookWinEvent", "Ptr", hook)
    }
    CallbackFree(callback)
}

QueueInputCheck(*)
{
    ; 合并连续事件，等微软拼音更新状态后只检查一次。
    SetTimer(CheckInputMode, -30)
}

ReadInputMode(hwnd)
{
    thread := DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0)
    layout := DllCall("GetKeyboardLayout", "UInt", thread, "Ptr") & 0xFFFF
    if (layout & 0x3FF) = 9 {
        return "EN"
    }
    if layout != 0x0804 {
        return ""
    }

    info := Buffer(8 + 6 * A_PtrSize + 16, 0)
    NumPut("UInt", info.Size, info)
    if !DllCall("GetGUIThreadInfo", "UInt", thread, "Ptr", info) {
        return ""
    }
    focus := NumGet(info, 8 + A_PtrSize, "Ptr")
    ime := DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", focus ? focus : hwnd, "Ptr")
    if !ime {
        return ""
    }
    ; WM_IME_CONTROL / IMC_GETCONVERSIONMODE，最低位表示中文模式。
    if !DllCall("SendMessageTimeout", "Ptr", ime, "UInt", 0x283, "Ptr", 1, "Ptr", 0,
        "UInt", 2, "UInt", 40, "Ptr*", &mode := 0, "Ptr") {
        return ""
    }
    return (mode & 1) ? "中" : "EN"
}

CheckInputMode()
{
    static previousMode := ""
    static badge := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000020")
    static label := badge.AddText("x0 y0 Center w42 h24 +0x200 cWhite")
    static hide := ObjBindMethod(badge, "Hide")

    hwnd := WinExist("A")
    if !hwnd {
        return
    }
    try {
        if WinGetClass(hwnd) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd|#32768)$" {
            return
        }
        mode := ReadInputMode(hwnd)
        if mode = "" || mode = previousMode || !WinActive(hwnd) {
            return
        }
        if previousMode = "" {
            previousMode := mode
            return
        }
        previousMode := mode
        if !CaretGetPos(&x, &y) {
            MouseGetPos(&x, &y)
        }
        badge.MarginX := 0
        badge.MarginY := 0
        badge.BackColor := mode = "中" ? "C42B32" : "167849"
        label.Text := mode
        ; 用完整屏幕定位光标，再按该屏幕的工作区避开任务栏。
        ControlGetPos(, , &badgeW, &badgeH, label)
        gap := 20
        edge := 5
        Loop MonitorGetCount() {
            MonitorGet(A_Index, &left, &top, &right, &bottom)
            if x < left || x >= right || y < top || y >= bottom {
                continue
            }
            MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
            if x - gap - badgeW >= left + edge {
                x := x - gap - badgeW
            } else {
                x := x + gap
            }
            if y - gap - badgeH >= top + edge {
                y := y - gap - badgeH
            } else {
                y := y + gap
            }
            x := Max(left + edge, Min(x, right - edge - badgeW))
            y := Max(top + edge, Min(y, bottom - edge - badgeH))
            break
        }
        badge.Show("NoActivate AutoSize x" x " y" y)
        SetTimer(hide, -800)
    }
}
