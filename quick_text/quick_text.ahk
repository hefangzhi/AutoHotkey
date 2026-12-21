#Requires AutoHotkey v2.0
#SingleInstance Force

pathsFile := A_ScriptDir "\paths.ini"
singleLine := "// gitignore"
multiLine := "
(
// gitignore-start
/*

*/
// gitignore-end
)"
commentPrompt := "使用 gitignoreline 添加注释"

CoordMode("Mouse", "Screen")
CoordMode("Caret", "Screen")
SetTimer(CheckInputMode, 250)

^!1::SendText(singleLine)
^!2::SendText(multiLine)
^!3::SendText(commentPrompt)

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

    shortcuts := Menu()
    shortcuts.Add("单行 gitignore`tCtrl+Alt+1", InsertText.Bind(target, singleLine))
    shortcuts.Add("多行 gitignore`tCtrl+Alt+2", InsertText.Bind(target, multiLine))
    shortcuts.Add(commentPrompt "`tCtrl+Alt+3", InsertText.Bind(target, commentPrompt))
    shortcuts.Add("切换 ChatGPT 主窗口`tCtrl+Alt+Z", ToggleChatGPT.Bind(target))
    shortcuts.Add()
    shortcuts.Add("增加不透明度`tCtrl+Alt+滚轮向上", AdjustOpacity.Bind(target, 10))
    shortcuts.Add("降低不透明度`tCtrl+Alt+滚轮向下", AdjustOpacity.Bind(target, -10))
    shortcuts.Add("恢复不透明`tCtrl+Alt+鼠标中键", AdjustOpacity.Bind(target, 0))
    popup.Add("快捷键备忘", shortcuts)
    popup.Add()
    popup.Add("打开脚本目录", (*) => Run(A_ScriptDir))
    popup.Add("重新加载", (*) => Reload())
    popup.Show()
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
    for line in StrSplit(IniRead(pathsFile, "Paths", , ""), "`n", "`r") {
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
        IniWrite(folder, pathsFile, "Paths", "Folder" index)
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
        if IniRead(pathsFile, "Paths", key, "") = folder {
            IniDelete(pathsFile, "Paths", key)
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

#HotIf OverTaskbar()
WheelUp::CycleWindows(-1)
WheelDown::CycleWindows(1)
#HotIf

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

CycleWindows(direction)
{
    static windows := [], index := 0, last := 0
    ; 连续滚动时保留窗口顺序，避免激活窗口改变顺序后只在两个窗口间来回切换。
    active := WinExist("A")
    if A_TickCount - last > 1500 || !index || windows[index] != active {
        windows := SwitchableWindows()
        index := 0
        for pos, hwnd in windows {
            if hwnd = active {
                index := pos
                break
            }
        }
    }
    Loop windows.Length {
        if !index && direction < 0 {
            index := 1
        }
        index := Mod(index - 1 + direction + windows.Length, windows.Length) + 1
        hwnd := windows[index]
        if hwnd = active || !WinExist(hwnd) {
            continue
        }
        try {
            if WinGetMinMax(hwnd) = -1 {
                WinRestore(hwnd)
            }
            WinActivate(hwnd)
            last := A_TickCount
            return
        }
    }
    index := 0
}

SwitchableWindows()
{
    windows := []
    for hwnd in WinGetList() {
        try {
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
    static previous := 0, previousMode := ""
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
        if mode = "" || (hwnd = previous && mode = previousMode) || !WinActive(hwnd) {
            return
        }
        previous := hwnd
        previousMode := mode
        if !CaretGetPos(&x, &y) {
            MouseGetPos(&x, &y)
        }
        badge.MarginX := 0
        badge.MarginY := 0
        badge.BackColor := mode = "中" ? "C42B32" : "167849"
        label.Text := mode
        scale := A_ScreenDPI / 96
        Loop MonitorGetCount() {
            MonitorGet(A_Index, &left, &top, &right, &bottom)
            if x >= left && x < right && y >= top && y < bottom {
                x := Min(x + 12, right - Ceil(42 * scale))
                y := Min(y + 22, bottom - Ceil(24 * scale))
                break
            }
        }
        badge.Show("NoActivate AutoSize x" x " y" y)
        SetTimer(hide, -800)
    }
}
