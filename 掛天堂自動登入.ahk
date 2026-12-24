; =====================================================================
;  掛天堂 自動登入（多帳號多開・視窗介面版）
;  需求：AutoHotkey v2.0 以上（https://www.autohotkey.com/）
;  直接雙擊本檔案執行，設定都在視窗裡完成，會自動存到 settings.ini
; =====================================================================
#Requires AutoHotkey v2.0
;@Ahk2Exe-SetName 掛天堂自動登入
;@Ahk2Exe-SetDescription 掛天堂 自動登入（多帳號）
;@Ahk2Exe-SetVersion 1.7.0
;@Ahk2Exe-UpdateManifest 1
#SingleInstance Force
Persistent

if !A_IsAdmin {
    try {
        if A_IsCompiled
            Run('*RunAs "' A_ScriptFullPath '" /restart')
        else
            Run('*RunAs "' A_AhkPath '" /restart "' A_ScriptFullPath '"')
    }
    ExitApp
}

; ---- 線上更新：新版程式下載完會用這個參數啟動，把自己複製蓋過舊版再重開 ----
if A_Args.Length >= 2 && A_Args[1] = "/finishupdate" {
    target := A_Args[2]
    loop 60 {
        try {
            FileCopy A_ScriptFullPath, target, 1
            Run '"' target '"'
            ExitApp
        }
        Sleep 500
    }
    MsgBox "更新失敗：沒辦法覆蓋舊的程式。`n" target "`n`n請關掉程式後再試一次。", "掛天堂自動登入", "Icon!"
    ExitApp
}

CoordMode "Mouse", "Client"
CoordMode "Pixel", "Client"

global APP_VERSION := "1.7.0"
global UPDATE_BASE := "https://raw.githubusercontent.com/nook21ic1/nook21ic-lineageR/main/"
global APP := "掛天堂 自動登入（多帳號）"
global CFG_FILE := A_ScriptDir "\settings.ini"
global IMG_DIR := A_ScriptDir "\img"
global CFG := Map()
CFG.CaseSense := false
global TimerAccountBoxes := [], TimerNext := Map(), TimersOn := false, BtnTimers := 0, TimerHkBox := 0, TimerHkNow := ""
global Fields := [], ImgStatus := Map(), LauncherCtrls := [], TargetStatus := Map(), TargetLabel := Map()
global Accounts := []
global G := 0, LogBox := 0, StatusText := 0, BtnStart := 0, BtnStop := 0, LV := 0
global ExeEdit := 0, GameProcEdit := 0, LauncherProcEdit := 0, UseLauncherCk := 0
global Running := false, Busy := false, Refreshing := false, Testing := false
global LaunchingAcc := 0, LastLaunchTick := 0, RR := 0, InMaintFlag := false

global DEFAULTS := Map(
    "General.AutoStart", "0",
    "General.MinimizeOnStart", "1",
    "Timers.Hotkey", "F1",
    "Fish.CheckSec", "900",
    "Timers.HoldMode", "掃描碼",
    "Fish.BagKey", "Tab",
    "Fish.AutoWater", "1",
    "Fish.WaterColor", "0x05727F",
    "Fish.WaterVar", "30",
    "Fish.WalkDir", "下",
    "Fish.WalkSteps", "6",
    "Shop.Key", "F8",
    "Shop.Price", "99999999",
    "Shop.BagKey", "Tab",
    "Shop.MoveToGrass", "1",
    "Game.GameExe", "",
    "Game.ProcessName", "",
    "Game.UseLauncher", "0",
    "Launcher.ProcessName", "",
    "Launcher.Wait", "3",
    "Launcher.Step1Wait", "3",
    "Launcher.Step2Wait", "3",
    "Launcher.Step3Wait", "2",
    "Launcher.Step4Wait", "2",
    "Launcher.Step5Wait", "2",
    "AFK.Key", "Home",
    "AFK.SoulKey", "F7",
    "AFK.DelayBeforeKey", "2",
    "Login.CharDoubleClick", "0",
    "Login.MaxRetry", "5",
    "Login.RetryCooldown", "120",
    "Disconnect.KillClient", "0",
    "Images.Variation", "40",
    "Timing.CheckInterval", "5",
    "Timing.LaunchGap", "5",
    "Timing.LaunchWait", "20",
    "Timing.AfterLoginWait", "8",
    "Timing.AfterNoticeWait", "3",
    "Timing.AfterCharSelectWait", "15",
    "Timing.AfterDisconnectWait", "5",
    "Timing.StuckTimeout", "300",
    "Input.SendMode", "Event",
    "Input.KeyDelay", "50",
    "Input.ForceEnglish", "1",
    "General.AutoUpdate", "1",
    "AFK.AutoClick", "1",
    "AFK.Minimize", "1",
    "AFK.Rekick", "1",
    "Timing.LoginSlot", "180",
    "Timing.GameOpenWait", "60",
    "Timing.AfterReconnect", "20",
    "Maint.Enabled", "1",
    "Maint.Start", "18:10",
    "Maint.End", "18:20",
    "Maint.After", "3"
)

DirCreate IMG_DIR
LoadConfig()
BuildGui()
CfgToGui()
ApplyTimerHotkey()
RefreshLV()
RefreshImgStatus()
ToggleLauncher()
G.Show()
Log("程式已開啟，共 " Accounts.Length " 個帳號")
SetTimer CleanupUpdateFile, -3000
SetTimer EnsureDefaultImages, -2000
if A_IsCompiled && N("General.AutoUpdate", 1) = 1
    SetTimer () => CheckUpdate(true), -4000
if N("General.AutoStart") = 1 && Validate() = ""
    StartMonitor()

; F12 緊急停止（不用也沒關係）
$F12:: StopMonitor()              ; F12：只停掛機監控

; =====================================================================
;  介面
; =====================================================================
BuildGui() {
    global G, LogBox, StatusText, BtnStart, BtnStop, LV, BtnTimers, TimerHkBox
    global ExeEdit, GameProcEdit, LauncherProcEdit, UseLauncherCk

    G := Gui("", APP)
    G.SetFont("s10", "Microsoft JhengHei UI")
    G.OnEvent("Close", OnClose)
    G.OnEvent("Size", OnGuiSize)

    tab := G.Add("Tab3", "x10 y10 w600 h375", ["① 基本", "② 登入器", "③ 帳號", "④ 座標", "⑤ 辨識", "⑥ 進階", "⑦ 定時", "⑧ 釣魚", "⑨ 擺攤"])

    ; ---------------- ① 基本設定 ----------------
    tab.UseTab(1)
    G.Add("Text", "x30 y53 w120", "遊戲/登入器路徑")
    ExeEdit := Reg("Game.GameExe", G.Add("Edit", "x155 y50 w340"))
    G.Add("Button", "x505 y49 w85", "瀏覽…").OnEvent("Click", BrowseExe)
    G.Add("Text", "x155 y78 w430 c808080", "有登入器的話選登入器，並到「② 登入器」設定要點的步驟")

    G.Add("Text", "x30 y123 w120", "遊戲主程式名稱")
    GameProcEdit := Reg("Game.ProcessName", G.Add("Edit", "x155 y120 w200"))
    G.Add("Button", "x365 y119 w150", "從開著的程式選…").OnEvent("Click", PickProcess.Bind(GameProcEdit))
    G.Add("Text", "x155 y148 w430 c808080", "真正的遊戲視窗，例如 Lineage.exe（不是登入器）")

    G.Add("Text", "x30 y198 w120", "進遊戲後按")
    keys := ["Home", "End", "Insert", "Delete", "PgUp", "PgDn"]
    loop 12
        keys.Push("F" A_Index)
    Reg("AFK.Key", G.Add("DropDownList", "x155 y195 w100", keys), "ddl")
    G.Add("Text", "x265 y198 w110 c808080", "← 開補血")
    G.Add("Text", "x375 y198 w90", "魂體轉換鍵")
    soulKeys := ["點圖示"]
    for k in keys
        soulKeys.Push(k)
    Reg("AFK.SoulKey", G.Add("DropDownList", "x465 y195 w100", soulKeys), "ddl")
    G.SetFont("s11 bold")
    G.Add("Button", "x30 y245 w560 h50", "🧙 設定精靈：一步一步帶你設定（第一次用請按這裡）").OnEvent("Click", RunWizard)
    G.SetFont("s10 norm")
    G.Add("Text", "x30 y312 w150", "目前版本 v" APP_VERSION)
    G.Add("Button", "x180 y307 w130", "🔄 檢查更新").OnEvent("Click", (*) => CheckUpdate(false))
    Reg("General.AutoUpdate", G.Add("Checkbox", "x325 y312", "開啟程式時自動檢查更新"), "check")
    G.Add("Text", "x30 y345 w560 c808080", "帳號密碼請到「③ 帳號清單」新增。")

    ; ---------------- ② 登入器 ----------------
    tab.UseTab(2)
    UseLauncherCk := Reg("Game.UseLauncher", G.Add("Checkbox", "x30 y45", "開遊戲要先經過登入器（開始圖標、選伺服器…）← 要先勾這個，下面才能設定"), "check")
    UseLauncherCk.OnEvent("Click", ToggleLauncher)

    t := G.Add("Text", "x30 y81 w110", "登入器程式名")
    LauncherProcEdit := Reg("Launcher.ProcessName", G.Add("Edit", "x145 y78 w200"))
    b := G.Add("Button", "x355 y77 w150", "從開著的程式選…")
    b.OnEvent("Click", PickProcess.Bind(LauncherProcEdit))
    LauncherCtrls.Push(t, LauncherProcEdit, b)

    t := G.Add("Text", "x30 y116 w110", "開啟後等待")
    e := Reg("Launcher.Wait", G.Add("Edit", "x145 y113 w55 Number"))
    t2 := G.Add("Text", "x205 y116 w140 c808080", "秒再開始點")
    t3 := G.Add("Text", "x345 y116 w150", "點完沒開出遊戲等")
    e3 := Reg("Timing.GameOpenWait", G.Add("Edit", "x495 y113 w45 Number"))
    t4 := G.Add("Text", "x545 y116 w50 c808080", "秒重開")
    LauncherCtrls.Push(t, e, t2, t3, e3, t4)

    t := G.Add("Text", "x30 y150 w570 c404040", "依序要點的按鈕：把畫面開到那一步 → 按「框選」→ 用滑鼠框住那顆按鈕（用不到的留空）")
    LauncherCtrls.Push(t)
    G.SetFont("s9")
    t := G.Add("Text", "x128 y172 w480 c808080", "X　　　 Y　　　　　　　　　　　　 在哪個程式　　　　　　　　　 點完等")
    G.SetFont("s10")
    LauncherCtrls.Push(t)
    stepNames := ["1 開始", "2 選伺服器", "3（選填）", "4（選填）", "5（選填）"]
    y := 192
    for i, nm in stepNames {
        k := "Launcher.Step" i
        t := G.Add("Text", "x30 y" (y + 3) " w95", nm)
        sx := Reg(k "X", G.Add("Edit", "x128 y" y " w50 Number"))
        sy := Reg(k "Y", G.Add("Edit", "x182 y" y " w50 Number"))
        sp := Reg(k "Proc", G.Add("Edit", "x342 y" y " w105 ReadOnly -TabStop"))
        b1 := G.Add("Button", "x238 y" (y - 1) " w50", "框選")
        b1.OnEvent("Click", PickLauncherStep.Bind(k, sx, sy, sp))
        b2 := G.Add("Button", "x292 y" (y - 1) " w45", "清除")
        b2.OnEvent("Click", ClearStep.Bind(k, sx, sy, sp))
        dc := Reg(k "Double", G.Add("Checkbox", "x452 y" (y + 2) " w68", "點兩下"), "check")
        sw := Reg(k "Wait", G.Add("Edit", "x522 y" y " w35 Number"))
        t2 := G.Add("Text", "x561 y" (y + 3) " w25", "秒")
        LauncherCtrls.Push(t, sx, sy, sp, b1, b2, dc, sw, t2)
        y += 30
    }
    b := G.Add("Button", "x30 y345 w250", "▶ 測試登入器步驟（會真的開遊戲）")
    b.OnEvent("Click", TestLauncher)
    LauncherCtrls.Push(b)

    ; ---------------- ③ 帳號清單 ----------------
    tab.UseTab(3)
    LV := G.Add("ListView", "x25 y45 w570 h250 Checked -Multi Grid", ["名稱", "帳號", "角色位置", "狀態"])
    LV.OnEvent("ItemCheck", LVCheck)
    LV.OnEvent("DoubleClick", EditSelected)
    G.Add("Button", "x25 y303 w75", "＋ 新增").OnEvent("Click", (*) => EditAccount(0))
    G.Add("Button", "x105 y303 w75", "修改").OnEvent("Click", EditSelected)
    G.Add("Button", "x185 y303 w75", "刪除").OnEvent("Click", DeleteAccount)
    G.Add("Button", "x300 y303 w140", "對選取的按掛機鍵").OnEvent("Click", AfkSelected)
    G.Add("Button", "x445 y303 w150", "重開選取的帳號").OnEvent("Click", RestartSelected)
    G.Add("Text", "x25 y340 w570 c808080", "打勾＝要掛的帳號，雙擊可修改。每個帳號會開一個遊戲視窗，`n視窗標題會加上【名稱】，程式重開後靠這個認回各自的視窗。")

    ; ---------------- ④ 登入座標 ----------------
    tab.UseTab(4)
    G.Add("Text", "x30 y45 w570 c404040", "把遊戲開到該畫面 → 按「框選」→ 用滑鼠框住那顆按鈕（程式會用圖片找它）。空白＝改按括號內的鍵。`n所有帳號共用。多開時會用最上面那個遊戲視窗。")
    rows := [
        ["Login.Agree",     "同意書「同意」鈕（空白＝Enter）"],
        ["Login.User",      "帳號輸入框"],
        ["Login.Pass",      "密碼輸入框（空白＝Tab）"],
        ["Login.LoginBtn",  "登入按鈕（空白＝Enter）"],
        ["Login.Notice",    "公告/確認鈕（沒有就空白）"],
        ["Login.Char",      "角色位置（空白＝預設角色）"],
        ["Login.StartBtn",  "開始遊戲鈕（空白＝Enter）"],
        ["Disconnect.OkBtn","斷線視窗確定（空白＝Enter）"]
    ]
    y := 88
    for r in rows {
        G.Add("Text", "x30 y" (y + 3) " w220", r[2])
        ex := Reg(r[1] "X", G.Add("Edit", "x255 y" y " w55 Number"))
        ey := Reg(r[1] "Y", G.Add("Edit", "x313 y" y " w55 Number"))
        st := G.Add("Text", "x512 y" (y + 3) " w85", "")
        TargetStatus[r[1]] := st
        TargetLabel[r[1]] := r[2]
        G.Add("Button", "x375 y" (y - 1) " w70", "框選").OnEvent("Click", PickTarget.Bind(r[1], ex, ey))
        G.Add("Button", "x450 y" (y - 1) " w55", "清除").OnEvent("Click", ClearTarget.Bind(r[1], ex, ey))
        y += 30
    }
    Reg("Login.CharDoubleClick", G.Add("Checkbox", "x30 y334", "角色要點兩下"), "check")
    Reg("Disconnect.KillClient", G.Add("Checkbox", "x180 y334", "斷線時直接關掉那個視窗重開（最穩）"), "check")
    G.Add("Text", "x30 y353 w570 c808080", "不同帳號角色位置不一樣的話，可以在帳號清單裡個別設定。")

    ; ---------------- ⑤ 畫面辨識 ----------------
    tab.UseTab(5)
    G.Add("Text", "x30 y45 w570 c404040", "程式靠這幾張小截圖判斷每個視窗在哪個畫面。把遊戲開到該畫面，按「框選截圖」，`n在遊戲上拖曳框出一小塊「固定不會動」的地方（按鈕、文字、介面框），不要框到角色或動畫。")
    imgs := [
        ["agree",      "同意書（選填）",   "例：「天堂使用者同意書」那排橘色標題"],
        ["login",      "登入畫面（必要）", "例：登入按鈕、帳號框旁的固定文字"],
        ["disconnect", "斷線提示（選填）", "例：斷線視窗上的文字或按鈕"],
        ["ingame",     "遊戲中（建議）",   "例：血條外框、小地圖框、快捷列"],
        ["popup_stat", "屬性點視窗（選填）", "跳出來會先按 Esc 關掉。例：框「詳細資訊 能力資訊」那排分頁"],
        ["server_err", "伺服器不能用（選填）", "登入時跳「目前無法使用此伺服器」→ 關掉重開。框那行字"]
    ]
    y := 86
    for it in imgs {
        G.Add("Text", "x30 y" (y + 3) " w140", it[2])
        st := G.Add("Text", "x170 y" (y + 3) " w110", "")
        ImgStatus[it[1]] := st
        G.Add("Button", "x285 y" y " w100", "框選截圖").OnEvent("Click", PickImage.Bind(it[1]))
        G.Add("Button", "x390 y" y " w70", "查看").OnEvent("Click", ViewImage.Bind(it[1]))
        G.Add("Button", "x465 y" y " w70", "刪除").OnEvent("Click", DeleteImage.Bind(it[1]))
        G.Add("Text", "x50 y" (y + 24) " w540 c808080", it[3])
        y += 43
    }
    G.Add("Text", "x30 y353 w110", "容許色差")
    Reg("Images.Variation", G.Add("Edit", "x140 y350 w60 Number"))
    G.Add("UpDown", "Range0-255")
    G.Add("Text", "x210 y353 w130 c808080", "認不到就調高")
    G.Add("Button", "x370 y348 w165", "🔍 測試辨識").OnEvent("Click", TestDetect)

    ; ---------------- ⑥ 進階 ----------------
    tab.UseTab(6)
    Reg("General.AutoStart", G.Add("Checkbox", "x30 y48", "開啟本程式時自動開始監控"), "check")
    Reg("General.MinimizeOnStart", G.Add("Checkbox", "x30 y73", "開始監控時收到系統列"), "check")
    Reg("Input.ForceEnglish", G.Add("Checkbox", "x320 y48", "打帳密前自動切成英文輸入"), "check")
    G.Add("Text", "x320 y76 w175", "登入卡住幾秒就強制關閉重登")
    Reg("Timing.LoginSlot", G.Add("Edit", "x500 y73 w55 Number"))
    adv := [
        ["Timing.CheckInterval",       "每個帳號幾秒檢查一次"],
        ["Timing.LaunchGap",           "每開一個遊戲間隔（秒）"],
        ["Timing.LaunchWait",          "開遊戲後等待讀取（秒）"],
        ["Timing.AfterLoginWait",      "送出帳密後等待（秒）"],
        ["Timing.AfterNoticeWait",     "按公告後等待（秒）"],
        ["Timing.AfterCharSelectWait", "選角後等進遊戲（秒）"],
        ["Timing.AfterDisconnectWait", "斷線處理後等待（秒）"],
        ["AFK.DelayBeforeKey",         "按掛機鍵前等待（秒）"],
        ["Timing.StuckTimeout",        "卡住多久重開（秒,0=關）"],
        ["Login.MaxRetry",             "連續登入失敗上限（次）"],
        ["Login.RetryCooldown",        "失敗後休息（秒）"],
        ["Input.KeyDelay",             "按鍵間隔（毫秒）"]
    ]
    for i, a in adv {
        col := Mod(i - 1, 2), row := (i - 1) // 2
        x := 30 + col * 290, yy := 130 + row * 30
        G.Add("Text", "x" x " y" (yy + 3) " w190", a[2])
        Reg(a[1], G.Add("Edit", "x" (x + 195) " y" yy " w60 Number"))
    }
    G.Add("Text", "x30 y" (130 + 6 * 30 + 3) " w190", "按鍵送法")
    Reg("Input.SendMode", G.Add("DropDownList", "x225 y" (130 + 6 * 30) " w80", ["Event", "Input", "Play"]), "ddl")
    Reg("AFK.AutoClick", G.Add("Checkbox", "x30 y100 w280", "自動點 ∞ 練功（總開關，各帳號可再設定）"), "check")
    Reg("AFK.Minimize", G.Add("Checkbox", "x320 y100 w270", "掛機開始後把遊戲視窗縮小"), "check")
    Reg("Maint.Enabled", G.Add("Checkbox", "x30 y334 w160", "每天維護時間暫停："), "check")
    Reg("Maint.Start", G.Add("Edit", "x192 y331 w55"))
    G.Add("Text", "x252 y334 w20", "到")
    Reg("Maint.End", G.Add("Edit", "x274 y331 w55"))
    G.Add("Text", "x334 y334 w105", "，結束後再等")
    Reg("Maint.After", G.Add("Edit", "x440 y331 w35 Number"))
    G.Add("Text", "x480 y334 w110", "分鐘才重登")
    G.Add("Text", "x30 y360 w570 c808080", "遊戲收不到按鍵或打字時，把「按鍵送法」換成 Input 或 Play 試試。")

    ; ---------------- ⑦ 定時按鍵 ----------------
    tab.UseTab(7)
    G.Add("Text", "x25 y45 w255 c404040", "每隔一段時間自動按鍵。`n長壓 0＝點一下，3＝按住 3 秒")
    G.Add("Text", "x285 y40 w140 c404040", "開／關快捷鍵（可自訂）")
    TimerHkBox := Reg("Timers.Hotkey", G.Add("ComboBox", "x285 y60 w130", ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F11", "ScrollLock", "Pause", "Insert", "^F1", "^F2", "!F1", "+F1"]), "combo")
    TimerHkBox.OnEvent("Change", (*) => ApplyTimerHotkey(true))
    G.SetFont("s11 bold")
    BtnTimers := G.Add("Button", "x430 y40 w170 h42", "▶ 開始定時按鍵")
    G.SetFont("s10 norm")
    BtnTimers.OnEvent("Click", (*) => ToggleTimers())
    G.SetFont("s9")
    G.Add("Text", "x25 y88 w40 c606060", "啟用")
    G.Add("Text", "x70 y88 w170 c606060", "帳號（全部或帳號名稱）")
    G.Add("Text", "x250 y88 w110 c606060", "按鍵")
    G.Add("Text", "x370 y88 w100 c606060", "每隔幾秒")
    G.Add("Text", "x475 y88 w120 c606060", "長壓幾秒（0＝點一下）")
    G.SetFont("s10")
    tkeys := []
    loop 12
        tkeys.Push("F" A_Index)
    loop 10
        tkeys.Push(String(A_Index - 1))
    for k in ["Space", "Enter", "Tab", "Esc", "Home", "End", "Insert", "Delete", "PgUp", "PgDn", "Up", "Down", "Left", "Right"]
        tkeys.Push(k)
    loop 26
        tkeys.Push(Chr(64 + A_Index))
    y := 108
    loop 8 {
        k := "Timer" A_Index
        Reg(k ".Enabled", G.Add("Checkbox", "x32 y" (y + 3) " w30"), "check")
        cb := Reg(k ".Account", G.Add("ComboBox", "x70 y" y " w170", ["全部"]), "combo")
        TimerAccountBoxes.Push(cb)
        Reg(k ".Key", G.Add("ComboBox", "x250 y" y " w110", tkeys), "combo")
        Reg(k ".Interval", G.Add("Edit", "x370 y" y " w70 Number"))
        Reg(k ".Hold", G.Add("Edit", "x475 y" y " w60 Number"))
        y += 30
    }
    G.Add("Text", "x25 y353 w70", "長壓方式")
    Reg("Timers.HoldMode", G.Add("DropDownList", "x95 y349 w100", ["掃描碼", "一般", "SendInput"]), "ddl")
    G.Add("Button", "x205 y347 w150 h28", "⌨ 測試長壓 5 秒").OnEvent("Click", TestHold)
    G.Add("Text", "x365 y353 w235 c808080", "遊戲沒反應就換一種方式再測")

    ; ---------------- ⑧ 釣魚 ----------------
    tab.UseTab(8)
    G.Add("Text", "x25 y45 w570 c404040", "帳號設定勾「🎣 自動釣魚」的帳號：進遊戲後打開背包、雙擊釣竿、點水面開始釣魚，`n之後每隔一段時間檢查「釣魚中」圖標，不見了就自動重新釣。")
    fimgs := [
        ["fish_rod", "背包裡的釣竿", "按 Tab 打開背包，只框住「保羅的釣竿」那一格的圖示"],
        ["fish_on",  "釣魚中圖標",   "釣魚時上方的釣魚介面，框住右邊不會動的沙漏和袋子圖示"]
    ]
    y := 92
    for it in fimgs {
        G.Add("Text", "x30 y" (y + 3) " w140", it[2])
        st := G.Add("Text", "x170 y" (y + 3) " w110", "")
        ImgStatus[it[1]] := st
        G.Add("Button", "x285 y" y " w100", "框選截圖").OnEvent("Click", PickImage.Bind(it[1]))
        G.Add("Button", "x390 y" y " w70", "查看").OnEvent("Click", ViewImage.Bind(it[1]))
        G.Add("Button", "x465 y" y " w70", "刪除").OnEvent("Click", DeleteImage.Bind(it[1]))
        G.Add("Text", "x50 y" (y + 29) " w520 c808080", it[3])
        y += 54
    }
    G.Add("Text", "x30 y207 w140", "水面位置 X / Y")
    fwx := Reg("Fish.WaterX", G.Add("Edit", "x170 y204 w55 Number"))
    fwy := Reg("Fish.WaterY", G.Add("Edit", "x230 y204 w55 Number"))
    fwc := Reg("Fish.WaterColor", G.Add("Edit", "x470 y204 w80"))
    G.Add("Button", "x290 y203 w95", "點選水面").OnEvent("Click", PickWater.Bind(fwx, fwy, fwc))
    G.Add("Button", "x390 y203 w70", "清除").OnEvent("Click", ClearCoord.Bind(fwx, fwy))
    G.Add("Text", "x555 y207 w40 c808080", "顏色")
    Reg("Fish.AutoWater", G.Add("Checkbox", "x50 y231 w540", "自動找藍色水面（位置空白、或點了沒開始釣時，找角色附近跟水面顏色一樣的地方）"), "check")
    G.Add("Text", "x30 y262 w140", "釣竿快捷鍵（選填）")
    Reg("Fish.RodKey", G.Add("ComboBox", "x170 y258 w80", ["", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]), "combo")
    G.Add("Text", "x260 y262 w335 c808080", "釣竿放在快捷列就選那格的鍵，不用開背包")
    G.Add("Text", "x30 y295 w140", "每隔幾秒檢查")
    Reg("Fish.CheckSec", G.Add("Edit", "x170 y292 w55 Number"))
    G.Add("Text", "x260 y295 w80", "背包鍵")
    Reg("Fish.BagKey", G.Add("ComboBox", "x320 y291 w80", ["Tab", "I", "^I"]), "combo")
    G.Add("Button", "x420 y288 w165 h30", "🎣 測試釣魚").OnEvent("Click", TestFish)
    G.Add("Text", "x30 y330 w140", "附近沒水面時往")
    Reg("Fish.WalkDir", G.Add("DropDownList", "x170 y326 w70", ["下", "左下", "右下", "左", "右", "上", "左上", "右上"]), "ddl")
    G.Add("Text", "x245 y330 w30", "走")
    Reg("Fish.WalkSteps", G.Add("Edit", "x275 y326 w45 Number"))
    G.Add("Text", "x325 y330 w270 c808080", "次找水池（0＝不走）")
    G.Add("Text", "x30 y355 w570 c808080", "釣魚開始後視窗會縮小，每次檢查時才打開看釣魚圖標，看完再縮回去。")

    ; ---------------- ⑨ 擺攤 ----------------
    tab.UseTab(9)
    G.Add("Text", "x25 y45 w570 c404040", "帳號設定勾「🏪 自動擺攤」的帳號：進遊戲後按商店鍵、點背包裡的道具、輸入價格、按確認開攤。`n角色要站在綠色草坪上、旁邊一格沒有人（登出時站好位置，重登會在原地）。")
    simgs := [
        ["shop_item",  "要賣的道具",   "打開背包，只框道具本身的圖案（右下角的數量數字不要框進去）"],
        ["shop_price", "價格提示字",   "道具拖到販售格子後跳出「提醒」視窗，只框「請設定1件物品的價格。」這行字"],
        ["shop_ok",    "確認按鈕",     "只框「確認」兩個字（個人商店那顆的小字程式已內建）"],
        ["shop_on",    "擺攤中的自己（選填）", "擺好攤後，框自己角色坐著擺攤的樣子（畫面正中間），有截就不會重擺"]
    ]
    y := 84
    for it in simgs {
        G.Add("Text", "x30 y" (y + 3) " w140", it[2])
        st := G.Add("Text", "x170 y" (y + 3) " w110", "")
        ImgStatus[it[1]] := st
        G.Add("Button", "x285 y" y " w100", "框選截圖").OnEvent("Click", PickImage.Bind(it[1]))
        G.Add("Button", "x390 y" y " w70", "查看").OnEvent("Click", ViewImage.Bind(it[1]))
        G.Add("Button", "x465 y" y " w70", "刪除").OnEvent("Click", DeleteImage.Bind(it[1]))
        G.Add("Text", "x50 y" (y + 25) " w540 c808080", it[3])
        y += 43
    }
    G.Add("Text", "x30 y262 w90", "商店鍵")
    Reg("Shop.Key", G.Add("ComboBox", "x110 y258 w70", ["F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]), "combo")
    G.Add("Text", "x200 y262 w50", "價格")
    Reg("Shop.Price", G.Add("Edit", "x245 y258 w110 Number"))
    G.Add("Text", "x370 y262 w60", "背包鍵")
    Reg("Shop.BagKey", G.Add("ComboBox", "x430 y258 w70", ["Tab", "I", "^I"]), "combo")
    G.Add("Text", "x30 y298 w140", "販售格子 X / Y")
    ssx := Reg("Shop.SlotX", G.Add("Edit", "x170 y295 w55 Number"))
    ssy := Reg("Shop.SlotY", G.Add("Edit", "x230 y295 w55 Number"))
    G.Add("Button", "x290 y294 w95", "點選位置").OnEvent("Click", PickCoord.Bind(ssx, ssy, "game"))
    G.Add("Button", "x390 y294 w70", "清除").OnEvent("Click", ClearCoord.Bind(ssx, ssy))
    G.Add("Text", "x50 y321 w540 c808080", "按 F8 打開個人商店後，點「販售」右邊第一個黑色格子（道具會拖到這裡）")
    G.Add("Button", "x420 y342 w165 h28", "🏪 測試擺攤").OnEvent("Click", TestShop)
    Reg("Shop.MoveToGrass", G.Add("Checkbox", "x30 y347 w385", "不在空的草坪上（或旁邊有人）就自動走到附近空草坪"), "check")

    ; ---------------- 下方控制區 ----------------
    tab.UseTab()
    G.SetFont("s11 bold")
    StatusText := G.Add("Text", "x10 y393 w600 h24", "")
    G.SetFont("s10 norm")
    BtnStart := G.Add("Button", "x10 y423 w200 h34", "▶ 開始掛機監控")
    BtnStart.OnEvent("Click", (*) => StartMonitor())
    BtnStop := G.Add("Button", "x220 y423 w130 h34 Disabled", "■ 停止")
    BtnStop.OnEvent("Click", (*) => StopMonitor())
    G.Add("Button", "x360 y423 w120 h34", "💾 儲存設定").OnEvent("Click", SaveClicked)
    G.Add("Button", "x490 y423 w120 h34", "📄 開啟紀錄").OnEvent("Click", (*) => FileExist(A_ScriptDir "\log.txt") ? Run(A_ScriptDir "\log.txt") : 0)
    LogBox := G.Add("Edit", "x10 y466 w600 h170 ReadOnly VScroll")

    A_TrayMenu.Delete()
    A_TrayMenu.Add("顯示視窗", (*) => ShowFromTray())
    A_TrayMenu.Add("停止監控", (*) => StopMonitor())
    A_TrayMenu.Add("定時按鍵 開／關", (*) => ToggleTimers())
    A_TrayMenu.Add("結束", (*) => OnClose())
    A_TrayMenu.Default := "顯示視窗"
    A_TrayMenu.ClickCount := 1          ; 點一下系統列圖示就打開
    A_IconTip := APP
}

Reg(key, ctrl, kind := "edit") {
    Fields.Push({key: key, ctrl: ctrl, kind: kind})
    return ctrl
}

CfgToGui() {
    for f in Fields {
        v := CFG.Has(f.key) ? CFG[f.key] : ""
        switch f.kind {
            case "check": f.ctrl.Value := (v = "1")
            case "ddl":
                try f.ctrl.Choose(v)
                catch
                    f.ctrl.Choose(1)
            case "combo":
                try f.ctrl.Text := v
            default: f.ctrl.Value := v
        }
    }
}

GuiToCfg() {
    for f in Fields
        CFG[f.key] := (f.kind = "ddl" || f.kind = "combo") ? f.ctrl.Text : String(f.ctrl.Value)
}

ToggleLauncher(*) {
    for c in LauncherCtrls
        c.Enabled := UseLauncherCk.Value
}

BrowseExe(*) {
    f := FileSelect(1 | 32, , "選擇遊戲主程式或登入器（Login.exe 這種「應用程式」）", "程式或捷徑 (*.exe; *.lnk)")
    if f = ""
        return
    f := FixExePath(f)
    if f = "" {
        MsgBox "請選擇「應用程式」(.exe) 或捷徑，不要選 .cfg、.dll 這類檔案。", APP, "Icon!"
        return
    }
    ExeEdit.Value := f
    if RegExMatch(f, "i)\.lnk$") {
        try {
            FileGetShortcut f, &tgt
            f := tgt
        }
    }
    SplitPath f, &name
    if UseLauncherCk.Value
        LauncherProcEdit.Value := name
    else if GameProcEdit.Value = ""
        GameProcEdit.Value := name
}

PickProcess(target, *) {
    myPid := DllCall("GetCurrentProcessId")
    seen := Map(), items := []
    for hwnd in WinGetList() {
        try {
            if !(WinGetStyle(hwnd) & 0x10000000)   ; 只列看得到的視窗
                continue
            if WinGetPID(hwnd) = myPid
                continue
            p := WinGetProcessName(hwnd)
            if seen.Has(p) || p = "explorer.exe" || p = "TextInputHost.exe" || p = "ApplicationFrameHost.exe"
                continue
            title := WinGetTitle(hwnd)
            seen[p] := 1
            items.Push(p "　｜　" (title = "" ? "（沒有標題）" : title))
        }
    }
    dlg := Gui("+Owner" G.Hwnd " +ToolWindow", "選擇程式")
    dlg.SetFont("s10", "Microsoft JhengHei UI")
    dlg.Add("Text", "w460", "請先把遊戲（或登入器）打開，再從下面選它。`n清單裡找不到的話，按最下面的「直接點視窗」。")
    lb := dlg.Add("ListBox", "w460 r14", items)
    ok := dlg.Add("Button", "w100 Default", "確定")
    byClick := dlg.Add("Button", "x+10 w250", "🖱 找不到？直接點視窗選")
    Choose(*) {
        if lb.Text = ""
            return
        target.Value := StrSplit(lb.Text, "　｜　")[1]
        dlg.Destroy()
    }
    ClickPick(*) {
        dlg.Hide()
        G.Hide()
        p := PickWindowProcess()
        G.Show()
        dlg.Destroy()
        if p != "" {
            target.Value := p
            Log("已選取程式：" p)
        }
    }
    ok.OnEvent("Click", Choose)
    lb.OnEvent("DoubleClick", Choose)
    byClick.OnEvent("Click", ClickPick)
    dlg.Show()
}

; 讓使用者在螢幕上點一個視窗，回傳它的程式名稱（點擊不會真的按到那個視窗）
PickWindowProcess() {
    vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
    ov.BackColor := "000000"
    ov.Show("x" vx " y" vy " w" vw " h" vh)
    WinSetTransparent 40, "ahk_id " ov.Hwnd
    CoordMode "Mouse", "Screen"
    CoordMode "ToolTip", "Screen"
    result := ""
    loop {
        MouseGetPos &mx, &my
        ToolTip "請在「登入器 / 遊戲」視窗上點一下`n（按右鍵或 Esc 取消）", mx + 20, my + 20
        if GetKeyState("Escape", "P") || GetKeyState("RButton", "P")
            break
        if GetKeyState("LButton", "P") {
            KeyWait "LButton"
            ov.Destroy()
            ov := 0
            Sleep 150
            h := DllCall("WindowFromPoint", "int64", (my << 32) | (mx & 0xFFFFFFFF), "ptr")
            root := h ? DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") : 0
            try result := WinGetProcessName("ahk_id " root)
            break
        }
        Sleep 20
    }
    ToolTip
    if ov
        ov.Destroy()
    CoordMode "Mouse", "Client"
    if result = ""
        return ""
    if MsgBox("你點的是：" result "`n`n要用這個嗎？", APP, "YesNo Icon?") != "Yes"
        return ""
    return result
}

; ---------------- 帳號清單 ----------------
NewAcc(name, user, pass, enabled := 1, cx := "", cy := "", prio := 0, soul := 0, hunt := 1, noMin := 0, death := 0, bless := "", fish := 0, shop := 0) {
    return {name: name, user: user, pass: pass, enabled: enabled, charX: cx, charY: cy, prio: prio, soul: soul, hunt: hunt, noMin: noMin
        , fish: fish, lastFishCheck: 0, fishFails: 0, shop: shop, shopDone: false, shopTries: 0, shopRetryAt: 0
        , deathWatch: death, lastDeathCheck: 0, pendingRevive: false, reviveAt: 0, bless: bless
        , hwnd: 0, state: "none", afk: false, attempts: 0, cooldownUntil: 0
        , nextCheck: 0, lastKnown: 0, launchStart: 0, needLauncherClick: false
        , known: Map(), status: "", slotStart: 0
        , pendingAfk: false, ingameSeen: false, ingameDebug: false, pid: 0, waitDebug: false}
}

ResetRuntime(a) {
    global LaunchingAcc
    if LaunchingAcc = a
        LaunchingAcc := 0
    a.hwnd := 0, a.state := "none", a.afk := false, a.attempts := 0
    a.pendingAfk := false, a.ingameSeen := false, a.ingameDebug := false, a.pid := 0, a.waitDebug := false
    a.pendingRevive := false, a.lastDeathCheck := 0, a.lastFishCheck := 0, a.fishFails := 0
    a.shopDone := false, a.shopTries := 0, a.shopRetryAt := 0
    a.cooldownUntil := 0, a.nextCheck := 0, a.lastKnown := A_TickCount
}

RefreshLV() {
    global Refreshing
    Refreshing := true
    LV.Delete()
    for a in Accounts
        LV.Add(a.enabled ? "Check" : "", (a.prio ? "★ " : "") a.name, a.user, CharText(a), a.status)
    LV.ModifyCol(1, 120), LV.ModifyCol(2, 120), LV.ModifyCol(3, 80), LV.ModifyCol(4, 245)
    Refreshing := false
    ; 定時按鍵的帳號選單跟著更新
    names := ["全部"]
    for a in Accounts
        names.Push(a.name)
    for cb in TimerAccountBoxes {
        cur := cb.Text
        cb.Delete()
        cb.Add(names)
        cb.Text := cur
    }
}

CharText(a) => ((a.charX != "" && a.charY != "") ? a.charX "," a.charY : "共用") (a.soul ? "｜魂體" : "") (a.hunt ? "" : "｜不練功") (a.noMin ? "｜不縮小" : "") (a.deathWatch ? "｜監測死亡" : "") (a.bless != "" ? "｜加護" a.bless : "") (a.fish ? "｜🎣釣魚" : "") (a.shop ? "｜🏪擺攤" : "")

LVCheck(ctrl, item, checked) {
    if Refreshing || item < 1 || item > Accounts.Length
        return
    Accounts[item].enabled := checked ? 1 : 0
    SaveConfig()
}

EditSelected(*) {
    if idx := LV.GetNext()
        EditAccount(idx)
}

EditAccount(idx) {
    if Running && idx = 0 {
        MsgBox "請先按「停止」再新增帳號。", APP, "Icon!"
        return
    }
    if idx > Accounts.Length
        return
    src := idx ? Accounts[idx] : NewAcc("", "", "")
    dlg := Gui("+Owner" G.Hwnd " +ToolWindow", idx ? "修改帳號" : "新增帳號")
    dlg.SetFont("s10", "Microsoft JhengHei UI")
    dlg.Add("Text", "x15 y18 w115", "名稱（自己看的）")
    eName := dlg.Add("Edit", "x135 y15 w200", src.name)
    dlg.Add("Text", "x15 y53 w115", "帳號")
    eUser := dlg.Add("Edit", "x135 y50 w200", src.user)
    dlg.Add("Text", "x15 y88 w115", "密碼")
    ePass := dlg.Add("Edit", "x135 y85 w200 Password", src.pass)
    dlg.Add("Text", "x15 y123 w115", "角色位置 X / Y")
    eCX := dlg.Add("Edit", "x135 y120 w60 Number", src.charX)
    eCY := dlg.Add("Edit", "x200 y120 w60 Number", src.charY)
    dlg.Add("Text", "x135 y148 w220 c808080", "空白＝用「④ 登入座標」的共用設定")
    ePrio := dlg.Add("Checkbox", "x15 y178 w330", "★ 優先帳號（最先登入、斷線最先重登）")
    ePrio.Value := src.prio ? 1 : 0
    eHunt := dlg.Add("Checkbox", "x15 y204 w330", "進遊戲後點 ∞ 開始內建練功")
    eHunt.Value := src.hunt ? 1 : 0
    eSoul := dlg.Add("Checkbox", "x15 y230 w330", "進遊戲後開啟「魂體轉換」（妖精）")
    eSoul.Value := src.soul ? 1 : 0
    eNoMin := dlg.Add("Checkbox", "x15 y256 w330", "掛機後不要縮小視窗（縮小容易閃退的帳號用）")
    eNoMin.Value := src.noMin ? 1 : 0
    eDeath := dlg.Add("Checkbox", "x15 y282 w340", "監測死亡：出現「遊戲結束」就按重新連線（要搭配不縮小）")
    eDeath.Value := src.deathWatch ? 1 : 0
    dlg.Add("Text", "x35 y311 w120", "不滅的加護剩")
    eBless := dlg.Add("Edit", "x155 y308 w50 Number", src.bless)
    dlg.Add("Text", "x210 y311 w160 c808080", "個（空白＝不檢查）")
    eFish := dlg.Add("Checkbox", "x15 y340 w340", "🎣 自動釣魚（不練功，改用「⑧ 釣魚」的設定釣魚）")
    eFish.Value := src.fish ? 1 : 0
    eShop := dlg.Add("Checkbox", "x15 y366 w340", "🏪 自動擺攤（不練功，改用「⑨ 擺攤」的設定開攤）")
    eShop.Value := src.shop ? 1 : 0
    ok := dlg.Add("Button", "x135 y400 w95 Default", "確定")
    cancel := dlg.Add("Button", "x240 y400 w95", "取消")

    SaveIt(*) {
        n := Trim(eName.Value), u := Trim(eUser.Value), p := ePass.Value
        if n = ""
            n := u
        if u = "" || p = "" {
            MsgBox "帳號和密碼都要填。", APP, "Icon!"
            return
        }
        if InStr(n, "【") || InStr(n, "】") {
            MsgBox "名稱不能有【】符號。", APP, "Icon!"
            return
        }
        for i, b in Accounts {
            if i != idx && b.name = n {
                MsgBox "名稱「" n "」已經有了，請換一個。", APP, "Icon!"
                return
            }
        }
        if idx {
            src.name := n, src.user := u, src.pass := p, src.charX := eCX.Value, src.charY := eCY.Value
            src.prio := ePrio.Value, src.soul := eSoul.Value, src.hunt := eHunt.Value, src.noMin := eNoMin.Value
            src.deathWatch := eDeath.Value, src.bless := eBless.Value, src.fish := eFish.Value, src.shop := eShop.Value
        } else
            Accounts.Push(NewAcc(n, u, p, 1, eCX.Value, eCY.Value, ePrio.Value, eSoul.Value, eHunt.Value, eNoMin.Value, eDeath.Value, eBless.Value, eFish.Value, eShop.Value))
        RefreshLV()
        GuiToCfg()
        SaveConfig()
        dlg.Destroy()
    }
    ok.OnEvent("Click", SaveIt)
    cancel.OnEvent("Click", (*) => dlg.Destroy())
    dlg.Show()
}

DeleteAccount(*) {
    idx := LV.GetNext()
    if !idx
        return
    if Running {
        MsgBox "請先按「停止」再刪除帳號。", APP, "Icon!"
        return
    }
    if MsgBox("確定刪除帳號「" Accounts[idx].name "」？", APP, "YesNo Icon?") = "Yes" {
        Accounts.RemoveAt(idx)
        RefreshLV()
        GuiToCfg()
        SaveConfig()
    }
}

AfkSelected(*) {
    idx := LV.GetNext()
    if !idx
        return
    a := Accounts[idx]
    GuiToCfg()
    if !FindAccWindow(a) {
        MsgBox "找不到「" a.name "」的遊戲視窗。", APP, "Icon!"
        return
    }
    PressAfk(a)
}

RestartSelected(*) {
    idx := LV.GetNext()
    if !idx
        return
    a := Accounts[idx]
    GuiToCfg()
    if MsgBox("要關掉「" a.name "」的遊戲視窗並重新登入嗎？", APP, "YesNo Icon?") != "Yes"
        return
    if FindAccWindow(a)
        KillAcc(a)
    else
        ResetRuntime(a)
    if !Running
        MsgBox "已關閉。按「開始掛機監控」後會重新登入。", APP
}

FindAccWindow(a) {
    if a.hwnd && WinExist("ahk_id " a.hwnd)
        return a.hwnd
    p := C("Game.ProcessName")
    if p = ""
        return 0
    for h in WinGetList("ahk_exe " p) {
        try {
            if InStr(WinGetTitle(h), Tag(a)) {
                a.hwnd := h
                return h
            }
        }
    }
    return 0
}

; ---------------- 座標 / 截圖 / 測試 ----------------
; ---- 按鈕圖片：框選一顆按鈕 → 存成小圖＋記下中心座標（找不到圖時的備用） ----
TargetImg(prefix) => IMG_DIR "\btn_" StrReplace(prefix, ".", "_") ".png"

PickLauncherStep(k, sx, sy, sp, *) {
    if Running {
        MsgBox "請先按「停止」再框選。", APP, "Icon!"
        return
    }
    G.Hide()
    r := CaptureTargetAny(TargetImg(k))
    G.Show()
    if !r
        return
    sx.Value := r.x, sy.Value := r.y, sp.Value := r.proc
    Log("已框選登入器按鈕：" r.proc "（中心 X=" r.x " Y=" r.y "）")
}

ClearStep(k, sx, sy, sp, *) {
    sx.Value := "", sy.Value := "", sp.Value := ""
    try FileDelete TargetImg(k)
}

PickTarget(prefix, ex, ey, *) {
    if Running {
        MsgBox "請先按「停止」再框選。", APP, "Icon!"
        return
    }
    GuiToCfg()
    hwnd := AnyGameWindow()
    if !hwnd {
        MsgBox "找不到遊戲視窗。`n請先把遊戲開到那個畫面，並確認「① 基本設定」裡的遊戲主程式名稱正確。", APP, "Icon!"
        return
    }
    G.Hide()
    ActivateGame(hwnd)
    WinGetClientPos(&cx, &cy, &cw, &ch, hwnd)
    r := DragSelect(cx, cy, cw, ch, "用滑鼠框住要點的按鈕（框剛好包住按鈕就好）")
    ok := r && SaveScreenRegion(r.x, r.y, r.w, r.h, TargetImg(prefix))
    G.Show()
    if ok {
        ex.Value := r.x - cx + r.w // 2, ey.Value := r.y - cy + r.h // 2
        Log("已框選按鈕（中心 X=" ex.Value " Y=" ey.Value "）")
    }
    RefreshImgStatus()
}

ClearTarget(prefix, ex, ey, *) {
    ex.Value := "", ey.Value := ""
    try FileDelete TargetImg(prefix)
    RefreshImgStatus()
}

; 全螢幕框選：回傳 {x, y（框中心在該視窗內的座標）, proc}，並把框起來的畫面存成 file
CaptureTargetAny(file) {
    vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
    r := DragSelect(vx, vy, vw, vh, "用滑鼠框住要點的按鈕（框剛好包住按鈕就好）")
    if !r
        return ""
    mx := r.x + r.w // 2, my := r.y + r.h // 2
    h := DllCall("WindowFromPoint", "int64", (my << 32) | (mx & 0xFFFFFFFF), "ptr")
    root := h ? DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") : 0
    if !root
        return ""
    try proc := WinGetProcessName("ahk_id " root)
    catch
        return ""
    WinGetClientPos(&cx, &cy, &cw, &ch, "ahk_id " root)
    l := Max(r.x, cx), t := Max(r.y, cy), rr := Min(r.x + r.w, cx + cw), bb := Min(r.y + r.h, cy + ch)
    if rr - l < 6 || bb - t < 6
        return ""
    if !SaveScreenRegion(l, t, rr - l, bb - t, file)
        return ""
    return {x: mx - cx, y: my - cy, proc: proc}
}

; 在 (x,y,w,h) 範圍蓋上遮罩讓使用者拖曳框選；回傳螢幕座標 {x,y,w,h} 或 ""
DragSelect(x, y, w, h, tip) {
    ov := MakeOverlay(x, y, w, h)
    sel := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x20")
    sel.BackColor := "FF3030"
    CoordMode "ToolTip", "Screen"
    CoordMode "Mouse", "Screen"
    r := ""
    loop {
        MouseGetPos &mx, &my
        ToolTip tip "`n（按右鍵或 Esc 取消）", mx + 20, my + 20
        if GetKeyState("Escape", "P") || GetKeyState("RButton", "P")
            break
        if GetKeyState("LButton", "P") {
            MouseGetPos &x1, &y1
            shown := false
            while GetKeyState("LButton", "P") {
                MouseGetPos &x2, &y2
                ww := Abs(x2 - x1), hh := Abs(y2 - y1)
                if ww > 2 && hh > 2 {
                    if !shown {
                        sel.Show("NA x" Min(x1, x2) " y" Min(y1, y2) " w" ww " h" hh)
                        WinSetTransparent 120, "ahk_id " sel.Hwnd
                        shown := true
                    } else
                        sel.Move(Min(x1, x2), Min(y1, y2), ww, hh)
                }
                Sleep 15
            }
            MouseGetPos &x2, &y2
            l := Max(Min(x1, x2), x), t := Max(Min(y1, y2), y)
            rr := Min(Max(x1, x2), x + w), bb := Min(Max(y1, y2), y + h)
            if rr - l >= 6 && bb - t >= 6
                r := {x: l, y: t, w: rr - l, h: bb - t}
            break
        }
        Sleep 15
    }
    ToolTip
    sel.Destroy()
    ov.Destroy()
    CoordMode "Mouse", "Client"
    if r
        Sleep 300          ; 等遮罩消失再截圖
    return r
}

; 全螢幕遮罩，讓使用者點一個位置；回傳 {x, y（該視窗內座標）, proc（視窗所屬程式）}
PickPointAnyWindow() {
    vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
    ov.BackColor := "000000"
    ov.Show("x" vx " y" vy " w" vw " h" vh)
    WinSetTransparent 40, "ahk_id " ov.Hwnd
    CoordMode "Mouse", "Screen"
    CoordMode "ToolTip", "Screen"
    res := ""
    loop {
        MouseGetPos &mx, &my
        ToolTip "在要點的按鈕上按一下滑鼠左鍵`n（按右鍵或 Esc 取消）", mx + 20, my + 20
        if GetKeyState("Escape", "P") || GetKeyState("RButton", "P")
            break
        if GetKeyState("LButton", "P") {
            KeyWait "LButton"
            ov.Destroy()
            ov := 0
            Sleep 150
            h := DllCall("WindowFromPoint", "int64", (my << 32) | (mx & 0xFFFFFFFF), "ptr")
            root := h ? DllCall("GetAncestor", "ptr", h, "uint", 2, "ptr") : 0
            if root {
                pt := Buffer(8)
                NumPut("int", mx, pt, 0)
                NumPut("int", my, pt, 4)
                DllCall("ScreenToClient", "ptr", root, "ptr", pt)
                try res := {x: NumGet(pt, 0, "int"), y: NumGet(pt, 4, "int"), proc: WinGetProcessName("ahk_id " root)}
            }
            break
        }
        Sleep 20
    }
    ToolTip
    if ov
        ov.Destroy()
    CoordMode "Mouse", "Client"
    return res
}

PickCoord(ex, ey, which, *) {
    if Running {
        MsgBox "請先按「停止」再抓座標。", APP, "Icon!"
        return
    }
    GuiToCfg()
    if which = "launcher" {
        p := C("Launcher.ProcessName")
        hwnd := p = "" ? 0 : WinExist("ahk_exe " p)
        what := "登入器"
    } else {
        hwnd := AnyGameWindow()
        what := "遊戲"
    }
    if !hwnd {
        MsgBox "找不到" what "視窗。`n請先把" what "打開到那個畫面，並確認「① 基本設定」裡的程式名稱正確。", APP, "Icon!"
        return
    }
    G.Hide()
    pt := PickPoint(hwnd)
    G.Show()
    if pt {
        ex.Value := pt.x, ey.Value := pt.y
        Log("已抓取座標 X=" pt.x " Y=" pt.y)
    }
}

ClearCoord(ex, ey, *) {
    ex.Value := "", ey.Value := ""
}

PickImage(name, *) {
    if Running {
        MsgBox "請先按「停止」再截圖。", APP, "Icon!"
        return
    }
    GuiToCfg()
    hwnd := AnyGameWindow()
    if !hwnd {
        MsgBox "找不到遊戲視窗。`n請先把遊戲打開到那個畫面，並確認「① 基本設定」裡的遊戲主程式名稱正確。", APP, "Icon!"
        return
    }
    G.Hide()
    ok := CaptureRect(hwnd, ImgPath(name))
    G.Show()
    RefreshImgStatus()
    Log(ok ? "已儲存截圖 " name ".png" : "已取消截圖")
}

ViewImage(name, *) {
    if FileExist(ImgPath(name))
        Run ImgPath(name)
    else
        MsgBox "還沒有這張截圖。", APP
}

DeleteImage(name, *) {
    if !FileExist(ImgPath(name))
        return
    if MsgBox("確定刪除這張截圖？", APP, "YesNo Icon?") = "Yes" {
        FileDelete ImgPath(name)
        RefreshImgStatus()
    }
}

RefreshImgStatus() {
    for prefix, st in TargetStatus {
        if FileExist(TargetImg(prefix)) {
            st.Value := "🖼 圖片"
            st.SetFont("c008000")
        } else {
            st.Value := ""
        }
    }
    for name, st in ImgStatus {
        if FileExist(ImgPath(name)) {
            st.Value := "✔ 已截圖"
            st.SetFont("c008000")
        } else {
            st.Value := "✘ 尚未截圖"
            st.SetFont("cC00000")
        }
    }
}

TestDetect(*) {
    if Running {
        MsgBox "請先按「停止」再測試。", APP, "Icon!"
        return
    }
    GuiToCfg()
    hwnd := AnyGameWindow()
    if !hwnd {
        MsgBox "找不到遊戲視窗，請先打開遊戲。", APP, "Icon!"
        return
    }
    G.Hide()
    ActivateGame(hwnd)
    Sleep 400
    res := "", fx := 0, fy := 0
    for it in [["agree", "同意書"], ["login", "登入畫面"], ["disconnect", "斷線提示"], ["ingame", "遊戲中"]] {
        if !FileExist(ImgPath(it[1])) {
            res .= "・" it[2] "：（沒有截圖）`n"
            continue
        }
        res .= "・" it[2] "：" (FindImage(hwnd, it[1], &fx, &fy) ? "✔ 找到了（位置 " fx ", " fy "）" : "✘ 目前畫面上沒有") "`n"
    }
    btns := ""
    for prefix, st in TargetStatus {
        f := TargetImg(prefix)
        if FileExist(f)
            btns .= "・" RegExReplace(TargetLabel[prefix], "（.*") "：" (FindImageFile(hwnd, f, &fx, &fy) ? "✔ 找到" : "✘ 目前畫面上沒有") "`n"
    }
    if btns != ""
        res .= "`n" btns
    G.Show()
    MsgBox "最上面那個遊戲視窗的辨識結果：`n`n" res "`n正常情況：只有「遊戲現在所在的畫面」會顯示找到。`n應該找到卻沒找到 → 調高容許色差，或重新截圖。", APP
}

SaveClicked(*) {
    GuiToCfg()
    SaveConfig()
    Log("設定已儲存")
}

; 視窗縮小 → 收到系統列（右下角時鐘旁）
OnGuiSize(guiObj, minMax, w, h) {
    if minMax = -1
        HideToTray()
}

HideToTray() {
    static told := false
    G.Hide()
    if !told {
        told := true
        TrayTip "程式在右下角系統列繼續執行，點圖示可以打開視窗。", APP
    }
}

ShowFromTray() {
    G.Show()
    try WinRestore("ahk_id " G.Hwnd)
    try WinActivate("ahk_id " G.Hwnd)
}

OnClose(*) {
    if Running && MsgBox("目前正在監控中，確定要結束程式嗎？`n（遊戲視窗不會被關掉）", APP, "YesNo Icon?") != "Yes"
        return true
    GuiToCfg()
    SaveConfig()
    ExitApp
}

; ---------------- 狀態 / 紀錄 ----------------
SetStatus(msg) {
    if !StatusText
        return
    if Running {
        on := 0, tot := 0
        for a in Accounts {
            if a.enabled {
                tot++
                if a.afk
                    on++
            }
        }
        StatusText.Value := "● 監控中（掛機中 " on " / " tot "）" (TimersOn ? "＋定時按鍵" : "") "｜ " msg
        StatusText.SetFont("c008000")
    } else {
        StatusText.Value := (TimersOn ? "● 定時按鍵中" : "○ 已停止") " ｜ " msg
        StatusText.SetFont(TimersOn ? "c008000" : "c606060")
    }
}

Log(msg) {
    line := FormatTime(, "MM/dd HH:mm:ss") "  " msg
    try FileAppend(FormatTime(, "yyyy/") line "`n", A_ScriptDir "\log.txt", "UTF-8")
    if LogBox {
        t := LogBox.Value
        if StrLen(t) > 20000
            t := SubStr(t, -15000)
        LogBox.Value := t (t = "" ? "" : "`r`n") line
        SendMessage 0x115, 7, 0, LogBox
    }
    SetStatus(msg)
}

SetAccStatus(a, s) {
    a.status := s
    for i, b in Accounts {
        if b = a {
            LV.Modify(i, "Col4", s)
            break
        }
    }
}

AccLog(a, msg) {
    Log("[" a.name "] " msg)
    SetAccStatus(a, msg)
}

; =====================================================================
;  監控主流程（每秒處理一個到期的帳號，輪流進行）
; =====================================================================
StartMonitor() {
    global Running, LaunchingAcc, LastLaunchTick, RR
    if Running
        return
    GuiToCfg()
    SaveConfig()
    errs := Validate()
    if errs != "" {
        MsgBox "還有設定沒完成：`n`n" errs, APP, "Icon!"
        return
    }
    for a in Accounts
        ResetRuntime(a)
    LaunchingAcc := 0, LastLaunchTick := 0, RR := 0

    ; 依視窗標題的【名稱】認回已經開著的視窗
    unknown := []
    for h in WinGetList("ahk_exe " C("Game.ProcessName")) {
        if !IsMainWindow(h)
            continue
        t := WinGetTitle(h), matched := false
        for a in Accounts {
            if !a.hwnd && InStr(t, Tag(a)) {
                a.hwnd := h, a.state := "check", a.afk := true
                a.shopDone := true                 ; 已經開著的擺攤帳號當作已在擺攤，不重擺（按商店鍵會把攤收掉）
                try a.pid := WinGetPID("ahk_id " h)
                matched := true
                break
            }
        }
        if !matched
            unknown.Push(h)
    }
    for a in Accounts
        if a.hwnd && a.enabled
            AccLog(a, "已認回原本的視窗（當作已在掛機）")
    if unknown.Length {
        r := MsgBox("發現 " unknown.Length " 個遊戲視窗不屬於任何帳號（可能是手動開的）。`n`n"
            . "是：把它們關掉，讓程式幫每個帳號重新登入（避免重複登入被踢）`n"
            . "否：不動它們，程式另外開新視窗", APP, "YesNoCancel Icon?")
        if r = "Cancel"
            return
        if r = "Yes" {
            for h in unknown
                try ProcessClose(WinGetPID(h))
            Sleep 2000
        }
    }

    Running := true
    SetKeyDelay N("Input.KeyDelay", 50), 30
    SetKeyDelay N("Input.KeyDelay", 50), 30, "Play"
    BtnStart.Enabled := false, BtnStop.Enabled := true
    Log("▶ 開始監控")
    if N("General.MinimizeOnStart") = 1
        HideToTray()
    SetTimer Tick, 1000
}

StopMonitor() {
    global Running, LaunchingAcc
    if !Running
        return
    Running := false
    LaunchingAcc := 0
    SetTimer Tick, 0
    BtnStart.Enabled := true, BtnStop.Enabled := false
    if TimersOn
        SetTimer TimerOnlyTick, 1000       ; 定時按鍵繼續單獨跑
    Log("■ 已停止監控")
}

Validate() {
    e := ""
    exe := C("Game.GameExe")
    if exe = "" || !FileExist(exe)
        e .= "・① 基本設定：還沒選遊戲/登入器路徑`n"
    else if FixExePath(exe) = ""
        e .= "・① 基本設定：路徑指到的不是程式（" exe "），請重新選 Login.exe 這種「應用程式」`n"
    else if FixExePath(exe) != exe {
        CFG["Game.GameExe"] := FixExePath(exe)
        ExeEdit.Value := CFG["Game.GameExe"]
    }
    if C("Game.ProcessName") = ""
        e .= "・① 基本設定：遊戲主程式名稱沒填`n"
    if N("Game.UseLauncher") = 1 && C("Launcher.ProcessName") = ""
        e .= "・② 登入器：登入器程式名沒填`n"
    cnt := 0
    for a in Accounts
        cnt += a.enabled ? 1 : 0
    if cnt = 0
        e .= "・③ 帳號清單：沒有任何打勾的帳號`n"
    if !FileExist(ImgPath("login"))
        e .= "・⑤ 畫面辨識：還沒截「登入畫面」`n"
    return e
}

Tick() {
    global Busy, RR, InMaintFlag, LaunchingAcc
    if Busy || !Running || Accounts.Length = 0
        return
    if InMaint() {
        if !InMaintFlag {
            InMaintFlag := true
            LaunchingAcc := 0
            Log("進入伺服器維護時間（" C("Maint.Start") "～" C("Maint.End") "），暫停自動登入")
        }
        SetStatus("伺服器維護中，結束後自動重新登入")
        return
    }
    if InMaintFlag {
        InMaintFlag := false
        for a in Accounts {
            a.attempts := 0, a.cooldownUntil := 0, a.nextCheck := 0
            if a.state = "launching"
                a.state := "none"
        }
        Log("維護時間結束，開始重新登入所有帳號")
    }
    if LaunchingAcc && A_TickCount - LaunchingAcc.slotStart > N("Timing.LoginSlot", 180) * 1000 {
        stuckAcc := LaunchingAcc
        Log("[" stuckAcc.name "] 超過 " N("Timing.LoginSlot", 180) " 秒還沒登入完成，強制關閉視窗，稍後重登")
        LaunchingAcc := 0
        if stuckAcc.hwnd
            KillAcc(stuckAcc)
        else
            ResetRuntime(stuckAcc)
        stuckAcc.nextCheck := A_TickCount + 15000      ; 先讓下一個帳號登，等一下再回來重試
    }
    if WinActive("ahk_id " G.Hwnd) && A_TimeIdlePhysical < 3000 {
        SetStatus("你正在操作設定視窗，停手 3 秒後繼續")
        return
    }
    Busy := true
    try {
        if TimersOn && RunDueTimer() {
            Busy := false
            return
        }
        cnt := Accounts.Length
        loop cnt {
            RR := Mod(RR, cnt) + 1
            a := Accounts[RR]
            if !a.enabled || A_TickCount < a.nextCheck
                continue
            Step(a)
            break
        }
    } catch as e {
        if e.Message != "STOPPED"
            Log("錯誤：" e.Message)
    } finally {
        Busy := false
    }
}

Step(a) {
    global LaunchingAcc, LastLaunchTick
    now := A_TickCount
    ; 正在登入的帳號每 1 秒檢查一次，其他帳號照設定
    a.nextCheck := now + (LaunchingAcc = a ? 1000 : Max(1, N("Timing.CheckInterval", 5)) * 1000)

    ; 遊戲有時會換一個新視窗（例如按完同意後）→ 用同一個程式找回新視窗
    if a.hwnd && !(WinExist("ahk_id " a.hwnd) && IsUsableWindow(a.hwnd)) {
        nh := 0
        if a.pid && ProcessExist(a.pid) {
            for h in WinGetList("ahk_pid " a.pid)
                if !IsBound(h) && IsUsableWindow(h) {
                    nh := h
                    break
                }
        }
        if nh {
            a.hwnd := nh
            Tag(a, true)
            AccLog(a, "遊戲換了新視窗，已重新對應")
        } else if !WinExist("ahk_id " a.hwnd) {
            ; 先找找看有沒有別的視窗標題寫著這個帳號（避免重複登入把自己踢掉）
            same := 0
            for h in WinGetList("ahk_exe " C("Game.ProcessName")) {
                t := ""
                try t := WinGetTitle("ahk_id " h)
                if !IsBound(h) && InStr(t, Tag(a)) {
                    same := h
                    break
                }
            }
            if same {
                a.hwnd := same
                try a.pid := WinGetPID("ahk_id " same)
                AccLog(a, "找到同名的遊戲視窗，直接認回，不重新登入")
            } else {
                AccLog(a, "遊戲視窗不見了（斷線或閃退），準備重開")
                ResetRuntime(a)
            }
        }
    }

    switch a.state {
        case "none":
            if LaunchingAcc || (LastLaunchTick && now - LastLaunchTick < N("Timing.LaunchGap", 5) * 1000) {
                a.nextCheck := now + 1000
                if a.status != "排隊等待開遊戲"
                    SetAccStatus(a, "排隊等待開遊戲")
                return
            }
            ; 優先帳號先登入：還有★帳號在排隊時，一般帳號先等
            if !a.prio && PriorityWaiting(a) {
                a.nextCheck := now + 1000
                if a.status != "排隊等待開遊戲（讓優先帳號先）"
                    SetAccStatus(a, "排隊等待開遊戲（讓優先帳號先）")
                return
            }
            LaunchFor(a)

        case "launching":
            h := FindNewGameWindow(a)
            if h {
                a.hwnd := h
                try a.pid := WinGetPID("ahk_id " h)
                Tag(a, true)
                LastLaunchTick := A_TickCount      ; 先不放開，等這個帳號進遊戲按完 Home 才開下一個
                a.state := "check"
                a.nextCheck := now + N("Timing.LaunchWait", 20) * 1000
                a.lastKnown := a.nextCheck
                AccLog(a, "遊戲已開啟，讀取中…")
                return
            }
            if now - a.launchStart > N("Timing.GameOpenWait", 60) * 1000 {
                AccLog(a, "點完登入器後 " N("Timing.GameOpenWait", 60) " 秒還沒開出遊戲，關掉登入器重新執行")
                RestartLauncher()
                LaunchingAcc := 0
                a.state := "none"
                a.nextCheck := now + 3000
                return
            }
            a.nextCheck := now + 1000

        case "afterLogin":
            DoCharSelect(a)

        case "check":
            ; 已在掛機且設定縮小：只確認視窗還在（斷線時視窗會直接消失），不把視窗叫出來
            if a.afk && (N("AFK.Minimize", 1) = 1 || a.noMin) && a.hwnd && WinExist("ahk_id " a.hwnd) {
                Tag(a, true)              ; 確保標題上有【名稱】，程式重開時才認得回來
                ; 剛按完重新連線、回到村莊 → 補開魂體轉換和 ∞（Home 還開著，不按）
                if a.pendingRevive {
                    if A_TickCount < a.reviveAt {
                        a.nextCheck := a.reviveAt
                        return
                    }
                    a.pendingRevive := false
                    AfterRevive(a)
                    return
                }
                ; 監測死亡：每 30 秒看一次有沒有「遊戲結束」視窗（不會把視窗叫到前面）
                if a.deathWatch && A_TickCount - a.lastDeathCheck > 30000 {
                    a.lastDeathCheck := A_TickCount
                    dx := 0, dy := 0
                    if FileExist(ImgPath("death")) && FindInWindowNoActivate(a.hwnd, ImgPath("death"), &dx, &dy) {
                        HandleDeath(a)
                        return
                    }
                }
                ; 自動擺攤：沒擺成功就每 2 分鐘再試，最多 5 次
                if a.shop && !a.shopDone && a.shopTries < 5 && A_TickCount > a.shopRetryAt {
                    a.shopTries++
                    a.shopRetryAt := A_TickCount + 120000
                    AccLog(a, "再試一次擺攤（第 " a.shopTries " 次）")
                    a.shopDone := DoShop(a.hwnd, "[" a.name "] ")
                    if !a.shopDone && a.shopTries >= 5
                        AccLog(a, "⚠ 擺攤試了 5 次都沒成功，請手動看一下位置")
                    if a.noMin = 0 && N("AFK.Minimize", 1) = 1 {
                        Tag(a, true)
                        try WinMinimize("ahk_id " a.hwnd)
                    }
                    return
                }
                ; 自動釣魚：每隔一段時間看釣魚中圖標還在不在
                if a.fish && A_TickCount - a.lastFishCheck > Max(20, N("Fish.CheckSec", 60)) * 1000 {
                    a.lastFishCheck := A_TickCount
                    CheckFishing(a)
                    return
                }
                if a.noMin {
                    try {
                        if WinGetMinMax("ahk_id " a.hwnd) = -1 {
                            WinRestore("ahk_id " a.hwnd)
                            AccLog(a, "這個帳號設定不縮小，已把視窗打開")
                        }
                    }
                }
                st := a.noMin ? "✔ 掛機中（視窗保持開著）" : "✔ 掛機中（已縮小）"
                if a.status != st
                    SetAccStatus(a, st)
                return
            }
            CheckScreen(a)
    }
}

LaunchFor(a) {
    global LaunchingAcc, LastLaunchTick
    exe := C("Game.GameExe")
    if !FileExist(exe) {
        AccLog(a, "找不到執行檔：" exe)
        a.nextCheck := A_TickCount + 30000
        return
    }
    a.known := Map()
    for h in WinGetList("ahk_exe " C("Game.ProcessName"))
        a.known[h] := 1
    a.state := "launching"
    a.launchStart := A_TickCount
    LaunchingAcc := a
    a.slotStart := A_TickCount
    LastLaunchTick := A_TickCount
    AccLog(a, "開啟遊戲中…")
    if LauncherProc() != "" {
        if !OpenLauncherAndRunSteps() {
            AccLog(a, "登入器沒有反應，稍後重試")
            LaunchingAcc := 0
            a.state := "none"
            a.nextCheck := A_TickCount + 15000
            return
        }
    } else {
        SplitPath exe, , &dir
        Run('"' FixExePath(exe) '"', dir)
    }
    a.launchStart := A_TickCount
    a.nextCheck := A_TickCount + 1000
}

; 登入器的一步：在該程式的視窗裡等按鈕圖片出現（最多 waitMs）再點；等不到就用座標點
; 回傳 "圖片辨識" / "座標" / ""（找不到視窗）
LauncherClickStep(proc, k, cnt, waitMs) {
    file := TargetImg(k)
    end := A_TickCount + waitMs
    fx := 0, fy := 0
    loop {
        h := WaitStepWindow(proc, 15000)
        if !h
            return ""
        if FileExist(file) {
            for hh in WinGetList("ahk_exe " proc) {     ; 每個視窗都找找看（選伺服器可能是另一個小視窗）
                try {
                    if IsBound(hh) || !IsUsableWindow(hh)
                        continue
                    WinActivate("ahk_id " hh)
                    WinWaitActive("ahk_id " hh, , 2)
                    MoveMouseAway()
                    Sleep 150
                    if FindImageFile(hh, file, &fx, &fy) {
                        sz := ImgSize(file)
                        Click((fx + sz.w // 2) " " (fy + sz.h // 2) " " cnt)
                        Sleep 150
                        MoveMouseAway()
                        return "圖片辨識"
                    }
                }
            }
        }
        if A_TickCount >= end
            break
        Wait(500)
    }
    ; 圖片沒找到 → 用框選時記下的座標，並把當時畫面存下來方便檢查
    h := WaitStepWindow(proc, 1000)
    if !h
        return ""
    WinActivate("ahk_id " h)
    WinWaitActive("ahk_id " h, , 3)
    Sleep 200
    if FileExist(file) {
        try {
            WinGetClientPos(&dx, &dy, &dw, &dh, "ahk_id " h)
            dbg := "debug_" StrReplace(k, ".", "_") ".png"
            SaveScreenRegion(dx, dy, dw, dh, IMG_DIR "\" dbg)
            Log("找不到按鈕圖片，已存下當時畫面 " dbg "（視窗 " dw "x" dh "，" (WinActive("ahk_id " h) ? "在最前面" : "不在最前面") "）")
        }
    }
    if ClickAt(k, cnt)
        return "座標"
    return ""
}

; 視窗是否「看得見、大小正常」（排除背景殘留的小視窗）
IsUsableWindow(h) {
    try {
        if !(WinGetStyle("ahk_id " h) & 0x10000000)
            return false
        if WinGetMinMax("ahk_id " h) = -1      ; 縮小中的視窗也算（不要把它叫出來）
            return true
        WinGetPos(, , &w, &hh, "ahk_id " h)
        return w >= 200 && hh >= 100
    }
    return false
}

UsableWindowOf(proc) {
    for h in WinGetList("ahk_exe " proc)
        if !IsBound(h) && IsUsableWindow(h)
            return h
    return 0
}

; 等某個程式出現看得見的視窗（排除已經屬於帳號的遊戲視窗），回傳最上層那個
WaitStepWindow(proc, ms) {
    end := A_TickCount + ms
    loop {
        if h := UsableWindowOf(proc)
            return h
        if A_TickCount > end
            return 0
        Wait(300)
    }
}

; 把登入器整個關掉（卡住時用），下次會重新執行 Login.exe
RestartLauncher() {
    lp := LauncherProc()
    if lp = ""
        return
    loop 5 {
        if !ProcessExist(lp)
            break
        try ProcessClose(lp)
        Sleep 500
    }
    Log("已關閉登入器 " lp)
}

; 開登入器（沒開的話）→ 依序點設定好的步驟（開始、選伺服器…）
OpenLauncherAndRunSteps() {
    lp := LauncherProc()
    if !UsableWindowOf(lp) {
        exe := FixExePath(C("Game.GameExe"))
        SplitPath exe, , &dir
        Log("開啟登入器：" exe)
        Run('"' exe '"', dir)
        end := A_TickCount + 60000
        while !UsableWindowOf(lp) {
            if A_TickCount > end {
                Log("等待登入器視窗逾時（確認「② 登入器」的程式名稱是否正確）")
                return false
            }
            Wait(500)
        }
        Wait(N("Launcher.Wait", 3) * 1000)
    } else
        Log("登入器已經開著，直接點步驟")
    did := 0
    loop 5 {
        k := "Launcher.Step" A_Index
        x := N(k "X"), y := N(k "Y")
        hasImg := FileExist(TargetImg(k))
        if !hasImg && (x <= 0 || y <= 0)
            continue
        proc := C(k "Proc", lp)           ; 這一步的按鈕在哪個程式的視窗上
        cnt := N(k "Double") = 1 ? 2 : 1
        how := LauncherClickStep(proc, k, cnt, hasImg ? 30000 : 0)
        if how = "" {
            Log("第 " A_Index " 步：等不到 " proc " 的視窗")
            return did > 0
        }
        did++
        Log("登入器：已點第 " A_Index " 步（" how "）")
        Wait(N(k "Wait", 2) * 1000)
    }
    if did = 0 {
        ; 沒設定任何步驟：不要亂按（按 Enter 會開到登入器上的網頁連結）
        Log("⚠ 登入器還沒設定步驟，請到「② 登入器」框選「開始」和伺服器按鈕")
        TrayTip "登入器還沒設定步驟，請到「② 登入器」設定", APP
        return false
    }
    return true
}

TestLauncher(*) {
    global Testing
    if Running {
        MsgBox "請先按「停止」再測試。", APP, "Icon!"
        return
    }
    GuiToCfg()
    if LauncherProc() = "" {
        MsgBox "請先勾選「開遊戲要先經過登入器」並填好登入器程式名。", APP, "Icon!"
        return
    }
    if !FileExist(C("Game.GameExe")) {
        MsgBox "請先到「① 基本設定」選登入器路徑。", APP, "Icon!"
        return
    }
    if MsgBox("會開啟登入器並依序點擊設定的步驟，可能會真的開一個遊戲視窗。`n要繼續嗎？", APP, "YesNo Icon?") != "Yes"
        return
    Testing := true
    G.Hide()
    try
        ok := OpenLauncherAndRunSteps()
    catch as e
        ok := false
    finally
        Testing := false
    G.Show()
    MsgBox ok ? "步驟都點完了。請看遊戲有沒有開起來；沒有的話調整座標或「點完等幾秒」。" : "登入器沒有開起來，請確認路徑和程式名稱。", APP
}

FindNewGameWindow(a) {
    for h in WinGetList("ahk_exe " C("Game.ProcessName")) {
        if a.known.Has(h) || IsBound(h) || !IsMainWindow(h)
            continue
        try pid := WinGetPID("ahk_id " h)
        catch
            continue
        owned := false
        for b in Accounts
            if b != a && b.pid && b.pid = pid
                owned := true
        if owned
            continue
        return h
    }
    return 0
}

PriorityWaiting(a) {
    now := A_TickCount
    for b in Accounts
        if b != a && b.enabled && b.prio && b.state = "none" && now >= b.cooldownUntil
            return true
    return false
}

IsBound(h) {
    for b in Accounts
        if b.hwnd = h
            return true
    return false
}

IsMainWindow(h) {
    try {
        if !(WinGetStyle(h) & 0x10000000)
            return false
        if WinGetMinMax(h) = -1      ; 縮小中的遊戲視窗也算（掛機中的帳號會被縮小）
            return true
        WinGetPos(, , &w, &hh, h)
        return w >= 400 && hh >= 300
    }
    return false
}

LauncherProc() => N("Game.UseLauncher") = 1 ? C("Launcher.ProcessName") : ""

CheckScreen(a) {
    hwnd := a.hwnd
    if !hwnd
        return
    ActivateGame(hwnd)
    Tag(a, true)
    now := A_TickCount

    if FindImage(hwnd, "disconnect") {
        a.afk := false
        AccLog(a, "偵測到斷線提示")
        if N("Disconnect.KillClient") = 1 {
            KillAcc(a)
            return
        }
        if !ClickTarget("Disconnect.OkBtn", 1, 2000)
            PressKey("{Enter}")
        a.lastKnown := now
        a.nextCheck := now + N("Timing.AfterDisconnectWait", 5) * 1000
        return
    }

    if FindImage(hwnd, "server_err") {
        a.afk := false, a.pendingAfk := false
        AccLog(a, "⚠ 目前無法使用此伺服器 → 關掉重開")
        KillAcc(a)
        a.nextCheck := A_TickCount + 20000        ; 等 20 秒再重開
        return
    }

    if FindImage(hwnd, "agree") {
        a.lastKnown := now
        if !ClickTarget("Login.Agree", 1, 1000)
            PressKey("{Enter}")
        AccLog(a, "已按同意書的「同意」")
        a.nextCheck := A_TickCount + 3000
        return
    }

    if FindImage(hwnd, "login") {
        a.afk := false, a.pendingAfk := false
        a.lastKnown := now
        if now < a.cooldownUntil {
            SetAccStatus(a, "登入失敗太多次，休息中…")
            return
        }
        a.attempts++
        AccLog(a, "登入畫面，第 " a.attempts " 次自動登入")
        DoLoginCredentials(a)
        if a.attempts >= N("Login.MaxRetry", 5) {
            cd := N("Login.RetryCooldown", 120)
            a.cooldownUntil := A_TickCount + cd * 1000
            a.attempts := 0
            AccLog(a, "連續登入失敗太多次，休息 " cd " 秒")
        }
        a.state := "afterLogin"
        a.nextCheck := A_TickCount + N("Timing.AfterLoginWait", 8) * 1000
        return
    }

    ; 剛選完角色（已等過讀取時間）、畫面也不是登入/同意書 → 直接按 Home 開始掛機
    if a.pendingAfk {
        a.pendingAfk := false
        a.lastKnown := now
        PressAfk(a)
        return
    }

    if FileExist(ImgPath("ingame")) {
        if FindImage(hwnd, "ingame") {
            a.lastKnown := now, a.attempts := 0, a.ingameSeen := true
            if !a.afk
                PressAfk(a)
            else if a.status != "✔ 掛機中"
                SetAccStatus(a, "✔ 掛機中")
            return
        }
        ; 「遊戲中」截圖認不到：存一張當時畫面方便重新截（每個帳號只存一次）
        if a.afk && !a.ingameSeen && !a.ingameDebug {
            a.ingameDebug := true
            try {
                WinGetClientPos(&dx, &dy, &dw, &dh, "ahk_id " hwnd)
                SaveScreenRegion(dx, dy, dw, dh, IMG_DIR "\debug_ingame.png")
                AccLog(a, "「遊戲中」截圖認不到，已存下當時畫面 debug_ingame.png")
            }
        }
        ; 只有「認到過」又消失太久，才判定卡住重開，避免截圖不準時誤關遊戲
        stuck := N("Timing.StuckTimeout", 300)
        if a.ingameSeen && stuck > 0 && now - a.lastKnown > stuck * 1000 {
            AccLog(a, "超過 " stuck " 秒認不出遊戲畫面，判定卡住，重開")
            KillAcc(a)
            return
        }
        if a.afk {
            fx2 := 0, fy2 := 0
            if a.hunt && N("AFK.Rekick", 1) = 1 && FileExist(TargetImg("AFK.AutoBtn")) && FindImageFile(hwnd, TargetImg("AFK.AutoBtn"), &fx2, &fy2) {
                AccLog(a, "內建掛機停了（∞ 變灰），重新啟動")
                StartAutoHunt(a)
            } else if a.status != "✔ 掛機中"
                SetAccStatus(a, "✔ 掛機中")
        } else {
            SetAccStatus(a, "畫面讀取中…")
            if !a.waitDebug && now - a.lastKnown > 30000 {
                a.waitDebug := true
                try {
                    WinGetClientPos(&dx, &dy, &dw, &dh, "ahk_id " hwnd)
                    SaveScreenRegion(dx, dy, dw, dh, IMG_DIR "\debug_wait.png")
                }
                AccLog(a, "等了 30 秒還認不出畫面（不是同意書/登入/遊戲中），已存下 debug_wait.png")
            }
        }
    } else if !a.afk {
        PressAfk(a)    ; 沒有「遊戲中」截圖：不在登入/斷線畫面就當作已進遊戲
    }
}

; 把遊戲視窗切成英文輸入（關掉中文輸入法、切到英文鍵盤）
EnsureEnglish(hwnd) {
    if N("Input.ForceEnglish", 1) != 1 || !hwnd
        return
    try {
        imeWnd := DllCall("imm32\ImmGetDefaultIMEWnd", "ptr", hwnd, "ptr")
        if imeWnd {
            SendMessage(0x283, 0x002, 0, , "ahk_id " imeWnd)   ; WM_IME_CONTROL, IMC_SETCONVERSIONMODE = 英數
            SendMessage(0x283, 0x006, 0, , "ahk_id " imeWnd)   ; IMC_SETOPENSTATUS = 關閉輸入法
        }
    }
    try {
        hkl := DllCall("LoadKeyboardLayout", "str", "00000409", "uint", 0, "ptr")   ; 英文(美國)鍵盤
        if hkl
            PostMessage(0x50, 0, hkl, , "ahk_id " hwnd)      ; WM_INPUTLANGCHANGEREQUEST
    }
    Sleep 300
}

DoLoginCredentials(a) {
    d := 500, clear := "{End}{BS 20}"
    EnsureEnglish(a.hwnd)
    ClickTarget("Login.User", 1, 3000)
    EnsureEnglish(a.hwnd)
    Wait(d)
    PressKey(clear)
    TypeText(a.user)
    Wait(d)
    if !ClickTarget("Login.Pass", 1, 1000)
        PressKey("{Tab}")
    Wait(d)
    PressKey(clear)
    TypeText(a.pass)
    Wait(d)
    if !ClickTarget("Login.LoginBtn", 1, 1000)
        PressKey("{Enter}")
    AccLog(a, "已送出帳號密碼")
}

DoCharSelect(a) {
    a.state := "check"
    if !a.hwnd || !WinExist("ahk_id " a.hwnd)
        return
    ActivateGame(a.hwnd)
    if FindImage(a.hwnd, "login") {      ; 還在登入畫面 = 登入失敗，交給下一輪重試
        AccLog(a, "登入似乎沒成功，稍後重試")
        a.nextCheck := A_TickCount + 3000
        return
    }
    if ClickTarget("Login.Notice", 1, FileExist(TargetImg("Login.Notice")) ? 3000 : 0)
        Wait(N("Timing.AfterNoticeWait", 3) * 1000)
    cnt := N("Login.CharDoubleClick") = 1 ? 2 : 1
    if IsNumber(a.charX) && IsNumber(a.charY) && a.charX > 0 && a.charY > 0 {
        Click(a.charX " " a.charY " " cnt)
        Sleep 150
    } else
        ClickTarget("Login.Char", cnt, 3000)
    Wait(500)
    if !ClickTarget("Login.StartBtn", 1, 3000)
        PressKey("{Enter}")
    a.nextCheck := A_TickCount + N("Timing.AfterCharSelectWait", 15) * 1000
    a.lastKnown := a.nextCheck
    a.pendingAfk := true
    AccLog(a, "已選角色，等待進入遊戲…")
}

PressAfk(a) {
    global LaunchingAcc
    if !a.hwnd || !WinExist("ahk_id " a.hwnd)
        return
    ActivateGame(a.hwnd)
    Sleep N("AFK.DelayBeforeKey", 2) * 1000
    ClosePopups(a.hwnd, "[" a.name "] ")
    ; 魂體轉換要在 Home 之前開（Home 開補血程式後再按技能會卡住）
    if a.soul {
        EnableSoul(a)
        ActivateGame(a.hwnd)
        Sleep 800
    }
    key := C("AFK.Key", "Home")
    PressKey("{" key "}")
    if LaunchingAcc = a {
        LaunchingAcc := 0
        Log("[" a.name "] 已完成登入，可以開下一個帳號")
    }
    a.afk := true, a.attempts := 0
    AccLog(a, "已按 " key "，補血程式啟動")
    if a.shop {
        Sleep 1000
        a.shopTries := 1
        a.shopDone := DoShop(a.hwnd, "[" a.name "] ")
        a.shopRetryAt := A_TickCount + 120000
    } else if a.fish {
        Sleep 1000
        DoFish(a.hwnd, "[" a.name "] ")
        a.lastFishCheck := A_TickCount
    } else if N("AFK.AutoClick", 1) = 1 && a.hunt
        StartAutoHunt(a)
    a.status := "✔ 掛機中"
    if N("AFK.Minimize", 1) = 1 && !a.noMin {
        Sleep 1000
        Tag(a, true)
        try WinMinimize("ahk_id " a.hwnd)
        AccLog(a, "已縮小遊戲視窗")
    }
}

; 開啟妖精「魂體轉換」：技能圖示右下 off（紅）→ 點一下 → on（綠）
EnableSoul(a) {
    off := ImgPath("skill_soul_off"), on := ImgPath("skill_soul_on")
    sk := C("AFK.SoulKey", "F7")
    useKey := sk != "" && sk != "點圖示"
    ActivateGame(a.hwnd)
    fx := 0, fy := 0
    ; 最多等 10 秒，讓技能列出現
    state := ""
    end := A_TickCount + 10000
    while A_TickCount < end {
        MoveMouseAway()
        if FileExist(on) && FindImageFile(a.hwnd, on, &fx, &fy) {
            state := "on"
            break
        }
        if FindSoulOff(a.hwnd, &fx, &fy, &off) {
            state := "off"
            break
        }
        Sleep 500
    }
    if state = "on" {
        AccLog(a, "魂體轉換已經是開啟（on）")
        return true
    }
    if state = "" {
        try {
            WinGetClientPos(&dx, &dy, &dw, &dh, "ahk_id " a.hwnd)
            SaveScreenRegion(dx, dy, dw, dh, IMG_DIR "\debug_soul.png")
        }
        if useKey {
            PressKey("{" sk "}")
            AccLog(a, "技能列上認不到魂體轉換圖示，直接按 " sk " 開啟（已存 debug_soul.png）")
            Sleep 800
            return true
        }
        AccLog(a, "技能列上認不到魂體轉換圖示（已存 debug_soul.png）")
        return false
    }
    ; state = "off"
    loop 2 {
        if useKey
            PressKey("{" sk "}")
        else {
            sz := ImgSize(off)
            Click((fx + sz.w // 2) " " (fy + sz.h // 2))
            Sleep 150
            MoveMouseAway()
        }
        Sleep 1200
        dummy := ""
        if (FileExist(on) && FindImageFile(a.hwnd, on, &fx, &fy)) || !FindSoulOff(a.hwnd, &fx, &fy, &dummy) {
            AccLog(a, "已開啟魂體轉換（on）" (useKey ? "，用 " sk : ""))
            return true
        }
    }
    AccLog(a, "按了魂體轉換但看起來還是 off，請檢查")
    return false
}

; 不把視窗叫到前面，直接在螢幕上這個視窗的範圍找圖（視窗要露在畫面上）
FindInWindowNoActivate(hwnd, file, &fx, &fy) {
    ok := false
    try {
        WinGetClientPos(&cx, &cy, &cw, &ch, "ahk_id " hwnd)
        CoordMode "Pixel", "Screen"
        ok := ImageSearch(&fx, &fy, cx, cy, cx + cw, cy + ch, "*" N("Images.Variation", 40) " " file)
    }
    CoordMode "Pixel", "Client"
    return ok
}

; 角色死亡（出現「遊戲結束」）→ 按「重新連線」回村莊
HandleDeath(a) {
    AccLog(a, "偵測到角色死亡（遊戲結束畫面），按「重新連線」")
    if a.bless != "" && IsNumber(a.bless) {
        a.bless := Max(0, Integer(a.bless) - 1)
        AccLog(a, "不滅的加護剩 " a.bless " 個")
        SaveConfig()
        RefreshLV()
    }
    ActivateGame(a.hwnd)
    MoveMouseAway()
    Sleep 300
    btn := ImgPath("btn_Death_Reconnect")
    fx := 0, fy := 0
    if FileExist(btn) && FindImageFile(a.hwnd, btn, &fx, &fy) {
        sz := ImgSize(btn)
        Click((fx + sz.w // 2) " " (fy + sz.h // 2))
        Sleep 150
        MoveMouseAway()
        a.pendingRevive := true
        a.reviveAt := A_TickCount + N("Timing.AfterReconnect", 20) * 1000
        a.nextCheck := a.reviveAt
        AccLog(a, "已按重新連線，等 " N("Timing.AfterReconnect", 20) " 秒回到村莊後補開掛機")
        return
    }
    AccLog(a, "找不到「重新連線」按鈕，改成關掉遊戲重新登入")
    KillAcc(a)
}

AfterRevive(a) {
    ActivateGame(a.hwnd)
    Sleep 500
    ClosePopups(a.hwnd, "[" a.name "] ")
    ; 不滅的加護用完 → 停在村莊不練功，避免死亡掉經驗
    noBless := (a.bless != "" && IsNumber(a.bless) && Integer(a.bless) <= 0)
    if !noBless && a.bless != "" && FileExist(ImgPath("bless")) {
        bx := 0, by := 0
        MoveMouseAway()
        if !FindImageFile(a.hwnd, ImgPath("bless"), &bx, &by) {
            noBless := true
            AccLog(a, "道具欄看不到不滅的加護圖示，當作已經用完")
        }
    }
    if noBless {
        AccLog(a, "⚠ 不滅的加護用完了，停在村莊不練功（補了加護後到帳號設定把數量改回來）")
        TrayTip "【" a.name "】不滅的加護用完，已停在村莊不練功", APP
        return
    }
    if a.soul
        EnableSoul(a)
    if N("AFK.AutoClick", 1) = 1 && a.hunt
        StartAutoHunt(a)
    AccLog(a, "回村後已補開掛機（Home 沒有重按）")
}

; =====================================================================
;  自動釣魚：（背包）雙擊釣竿 → 點水面 → 確認出現釣魚中圖標
; =====================================================================
DoFish(hwnd, who := "") {
    if !hwnd || !WinExist("ahk_id " hwnd)
        return false
    try {
        if WinGetMinMax("ahk_id " hwnd) = -1 {
            WinRestore("ahk_id " hwnd)
            Sleep 1500
        }
    }
    ActivateGame(hwnd)
    MoveMouseAway()
    Sleep 500
    ClosePopups(hwnd, who)
    fx := 0, fy := 0
    if FindImage(hwnd, FishOnName(), &fx, &fy)
        return true                                   ; 已經在釣了
    wx := N("Fish.WaterX", 0), wy := N("Fish.WaterY", 0)
    auto := N("Fish.AutoWater", 1) = 1
    ; 位置落在下方快捷列／上方介面 → 當作沒設定（點到會變成用別的東西）
    try {
        WinGetClientPos(, , , &ch, "ahk_id " hwnd)
        WinGetClientPos(, , &cw2, , "ahk_id " hwnd)
        if wy > 0 && (wy > ch * 0.86 || wy < ch * 0.10 || (wx < cw2 * 0.36 && wy > ch * 0.72)) {
            Log(who "水面位置 Y=" wy " 落在介面上，改用自動找水面")
            wx := 0, wy := 0
        }
    }
    if wx <= 0 || wy <= 0 {
        if !auto || !FindWaterOrWalk(hwnd, &wx, &wy, who) {
            Log(who "⚠ 找不到水面（到「⑧ 釣魚」點選水面）")
            return false
        }
        Log(who "自動找到水面 " wx "," wy)
    }
    if CastAt(hwnd, wx, wy, who)
        return true
    ; 沒開始釣（例如「無法在這個地區使用釣竿」）→ 換別塊水面再試，試過的位置不再點
    if !auto || !FileExist(ImgPath(FishOnName()))
        return false
    tried := [[wx, wy]]
    loop 3 {
        ax := 0, ay := 0
        if !FindWaterOrWalk(hwnd, &ax, &ay, who, tried) {
            Log(who "找不到其他可以試的水面")
            return false
        }
        tried.Push([ax, ay])
        Log(who "換一塊水面再試 " ax "," ay)
        if CastAt(hwnd, ax, ay, who)
            return true
    }
    Log(who "⚠ 換了 3 個水面都沒開始釣魚")
    return false
}

; 使用釣竿 → 點水面 → 確認
CastAt(hwnd, wx, wy, who) {
    fx := 0, fy := 0
    rodKey := Trim(C("Fish.RodKey", ""))
    bagKey := C("Fish.BagKey", "Tab")
    bagOpened := false
    if rodKey != "" {
        PressKey("{" rodKey "}")
    } else {
        rod := ImgPath("fish_rod")
        if !FileExist(rod) {
            Log(who "⚠ 還沒截「背包裡的釣竿」圖（到「⑧ 釣魚」框選截圖）")
            return false
        }
        r := BagFind(hwnd, "fish_rod", bagKey)
        if r < 0 {
            Log(who "背包裡找不到保羅的釣竿（圖示被捲到下面了？）")
            return false
        }
        bagOpened := (r = 1)                            ; 是程式打開的，釣完再關
        FindImage(hwnd, "fish_rod", &fx, &fy)
        sz := ImgSize(rod)
        Click((fx + sz.w // 2) " " (fy + sz.h // 2))
        Sleep 80
        Click((fx + sz.w // 2) " " (fy + sz.h // 2))
    }
    Sleep 800
    Click(wx " " wy)                                 ; 點水面
    Sleep 300
    MoveMouseAway()
    if bagOpened {
        Sleep 600
        PressKey("{" bagKey "}")                     ; 關背包
    }
    if !FileExist(ImgPath(FishOnName())) {
        Log(who "🎣 已拋竿（沒有「釣魚中圖標」截圖，無法確認）")
        return true
    }
    loop 10 {
        Sleep 500
        if FindImage(hwnd, FishOnName(), &fx, &fy) {
            Log(who "🎣 開始釣魚")
            return true
        }
    }
    Log(who "點了水面，但沒看到釣魚中圖標（水面位置對嗎？）")
    return false
}

; 附近找不到水面 → 往設定的方向走幾步再找
FindWaterOrWalk(hwnd, &wx, &wy, who := "", tried := "") {
    if FindWater(hwnd, &wx, &wy, tried)
        return true
    steps := N("Fish.WalkSteps", 6)
    if steps <= 0
        return false
    try WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    catch
        return false
    ; 8 個方向（順時針），被人擋住就輪流試旁邊的方向繞過去
    names := ["下", "左下", "左", "左上", "上", "右上", "右", "右下"]
    vecs := [[0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1], [1, 0], [1, 1]]
    base := 1
    for i, nm in names
        if nm = C("Fish.WalkDir", "下")
            base := i
    detour := [0, 1, -1, 2, -2]                    ; 原方向 → 斜 45 度兩邊 → 橫 90 度兩邊
    k := 1, stuck := 0
    Log(who "附近沒看到水池，往" names[base] "走找找看")
    loop steps {
        idx := Mod(base - 1 + detour[k] + 8, 8) + 1
        d := vecs[idx]
        px := w // 2 + Round(d[1] * w * 0.22)
        py := Min(Round(h * 0.80), Max(Round(h * 0.15), h // 2 + Round(d[2] * h * 0.22)))
        ActivateGame(hwnd)
        MoveMouseAway()
        g1 := GrabClient(hwnd)
        Click(px " " py)
        Sleep 2500
        MoveMouseAway()
        Sleep 300
        g2 := GrabClient(hwnd)
        if FindWater(hwnd, &wx, &wy, tried) {
            Log(who "走了 " A_Index " 次，找到水池")
            return true
        }
        if g1 && g2 && !ScreenMoved(g1, g2) {
            ; 畫面幾乎沒動＝被人物或障礙物卡住 → 換下一個方向
            k := Mod(k, detour.Length) + 1
            stuck++
            Log(who "好像被擋住了，改往" names[Mod(base - 1 + detour[k] + 8, 8) + 1] "繞過去")
        } else {
            if k != 1 && stuck
                k := 1                             ; 繞開了，下一步回到原本的方向
            stuck := 0
        }
    }
    Log(who "走了 " steps " 次還是沒找到水池")
    return false
}

; 兩張畫面比較：角色有走動的話鏡頭會跟著移動，大部分的點都會變
ScreenMoved(g1, g2) {
    if g1.w != g2.w || g1.h != g2.h
        return true
    total := 0, changed := 0
    y := Round(g1.h * 0.12)
    while y < Round(g1.h * 0.80) {
        x := Round(g1.w * 0.05)
        while x < Round(g1.w * 0.75) {
            o := (y * g1.w + x) * 4
            c1 := NumGet(g1.buf, o, "uint"), c2 := NumGet(g2.buf, o, "uint")
            if Abs(((c1 >> 16) & 255) - ((c2 >> 16) & 255)) + Abs(((c1 >> 8) & 255) - ((c2 >> 8) & 255)) + Abs((c1 & 255) - (c2 & 255)) > 60
                changed++
            total++
            x += 37
        }
        y += 29
    }
    return total && changed / total > 0.45
}

; 在角色附近找水面顏色（由中間往外擴大找，避開上方和下方介面）
FindWater(hwnd, &wx, &wy, tried := "") {
    color := C("Fish.WaterColor", "0x05727F"), var := N("Fish.WaterVar", 30)
    if color = "0x2AA8C8"                     ; 舊版預設的顏色太亮，換成實際水池的深藍綠色
        color := "0x05727F"
    ActivateGame(hwnd)
    MoveMouseAway()
    Sleep 200
    g := GrabClient(hwnd)
    if !g
        return false
    w := g.w, h := g.h, cx := w // 2, cy := h // 2
    top := Round(h * 0.10), bot := Round(h * 0.84)
    best := 0, bx := 0, by := 0
    y := top
    while y <= bot {
        x := 10
        while x < w - 10 {
            if !(x < w * 0.36 && y > h * 0.72) && WaterPx(g, x, y, color, var) {
                d := Sqrt((x - cx) ** 2 + ((y - cy) * 2) ** 2)
                if (best = 0 || d < best) && !NearTried(x, y, tried)
                    && WaterPx(g, x + 12, y, color, var + 10) && WaterPx(g, x - 12, y, color, var + 10)
                    && WaterPx(g, x, y + 10, color, var + 10) && WaterPx(g, x, y - 10, color, var + 10)
                    best := d, bx := x, by := y
            }
            x += 16
        }
        y += 12
    }
    if !best
        return false
    wx := bx, wy := by
    return true
}

WaterPx(g, x, y, color, var) {
    if x < 0 || y < 0 || x >= g.w || y >= g.h
        return false
    return ColorNear(NumGet(g.buf, (y * g.w + x) * 4, "uint") & 0xFFFFFF, color, var)
}

; 跟試過的水面距離太近（同一塊）就跳過
NearTried(x, y, tried) {
    if !IsObject(tried)
        return false
    for p in tried
        if Abs(p[1] - x) < 90 && Abs(p[2] - y) < 60
            return true
    return false
}

; 確認這附近一整片都是水的顏色（不是單一個藍點）
IsWaterAt(x, y, color, var) {
    for d in [[0, 0], [12, 0], [-12, 0], [0, 10], [0, -10]] {
        try c := PixelGetColor(x + d[1], y + d[2])
        catch
            return false
        if !ColorNear(c, color, var + 10)
            return false
    }
    return true
}

ColorNear(c1, c2, var) {
    c1 := Integer(c1), c2 := Integer(c2)
    return Abs(((c1 >> 16) & 255) - ((c2 >> 16) & 255)) <= var
        && Abs(((c1 >> 8) & 255) - ((c2 >> 8) & 255)) <= var
        && Abs((c1 & 255) - (c2 & 255)) <= var
}

; 點選水面：記住位置，也記住那一點的顏色（給自動找水面用）
PickWater(ex, ey, ec, *) {
    if Running {
        MsgBox "請先按「停止」再點選。", APP, "Icon!"
        return
    }
    GuiToCfg()
    hwnd := AnyGameWindow()
    if !hwnd {
        MsgBox "找不到遊戲視窗。", APP, "Icon!"
        return
    }
    G.Hide()
    pt := PickPoint(hwnd)
    if pt {
        ActivateGame(hwnd)
        MoveMouseAway()
        Sleep 300
        try ec.Value := PixelGetColor(pt.x, pt.y)
        ex.Value := pt.x, ey.Value := pt.y
        Log("已記住水面 X=" pt.x " Y=" pt.y "，顏色 " ec.Value)
    }
    G.Show()
}

; 釣魚中圖標：截圖框太大（含會變的數字、藍條）就改用只有沙漏和袋子的小圖
FishOnName() {
    f := ImgPath("fish_on")
    if FileExist(f) {
        sz := ImgSize(f)
        if sz.w <= 150
            return "fish_on"
        ; 整個釣魚介面 → 只取右上的沙漏和袋子
        if DerivedImg("fish_on", "fish_on_c", Round(sz.w * 0.657), Round(sz.h * 0.12), Round(sz.w * 0.143), Round(sz.h * 0.39))
            return "fish_on_c"
    }
    if FileExist(ImgPath("fish_on_icon"))
        return "fish_on_icon"
    return "fish_on"
}

; 屬性點視窗：框成整個視窗（裡面數值每隻角色不同）→ 只取最上面「詳細資訊 能力資訊」分頁那排
PopupName() {
    f := ImgPath("popup_stat")
    if !FileExist(f)
        return "popup_stat"
    sz := ImgSize(f)
    if sz.w <= 300 && sz.h <= 60
        return "popup_stat"
    if DerivedImg("popup_stat", "popup_stat_c", 0, 0, Min(250, sz.w), Min(28, sz.h))
        return "popup_stat_c"
    return "popup_stat"
}

; 從使用者的截圖剪出一小塊（原圖更新就重剪）
DerivedImg(srcName, dstName, x, y, w, h) {
    src := ImgPath(srcName), dst := ImgPath(dstName)
    if FileExist(dst) && FileGetTime(dst) >= FileGetTime(src)
        return true
    try FileDelete dst
    return CropImage(src, dst, x, y, w, h)
}

CheckFishing(a) {
    if !FileExist(ImgPath(FishOnName()))
        return
    minimized := false
    try minimized := (WinGetMinMax("ahk_id " a.hwnd) = -1)
    fx := 0, fy := 0
    if !minimized && FindInWindowNoActivate(a.hwnd, ImgPath(FishOnName()), &fx, &fy) {
        a.fishFails := 0
        return
    }
    ; 可能被別的視窗擋住、縮小，或真的停了 → 叫到前面再確認（看到圖標就不找水面），停了就重釣
    if DoFish(a.hwnd, "[" a.name "] ")
        a.fishFails := 0
    else {
        a.fishFails++
        if a.fishFails >= 3 {
            AccLog(a, "⚠ 連續 3 次沒釣成功，5 分鐘後再試")
            a.lastFishCheck := A_TickCount + 240000
            a.fishFails := 0
        }
    }
    if minimized && !a.noMin && N("AFK.Minimize", 1) = 1 {
        Sleep 500
        Tag(a, true)
        try WinMinimize("ahk_id " a.hwnd)
    }
}

TestFish(*) {
    if Running {
        MsgBox "請先按「停止」再測試。", APP, "Icon!"
        return
    }
    GuiToCfg()
    SaveConfig()
    if MsgBox("角色先站到釣魚點。`n按「確定」後，3 秒內在要測試的遊戲視窗上點一下。", APP, "OKCancel Iconi") != "OK"
        return
    G.Hide()
    Sleep 3000
    hwnd := WinExist("A")
    p := C("Game.ProcessName")
    ok := false
    if hwnd && p != "" && WinGetProcessName("ahk_id " hwnd) = p
        ok := DoFish(hwnd, "[測試] ")
    else
        Log("[測試] 目前不是遊戲視窗，取消")
    G.Show()
    RefreshImgStatus()
    MsgBox ok ? "🎣 釣魚成功開始！" : "沒有成功，請看下面的紀錄。", APP
}

; =====================================================================
;  自動擺攤：商店鍵 → 點背包道具 → 輸入價格 → 確認 → 個人商店確認
; =====================================================================
ClickImg(hwnd, name, count := 1) {
    fx := 0, fy := 0
    if !FindImage(hwnd, name, &fx, &fy)
        return false
    sz := ImgSize(ImgPath(name))
    cx := fx + sz.w // 2, cy := fy + sz.h // 2
    loop count {
        Click(cx " " cy)
        if A_Index < count
            Sleep 80
    }
    Sleep 150
    MoveMouseAway()
    return true
}

WaitImg(hwnd, name, ms) {
    end := A_TickCount + ms
    loop {
        fx := 0, fy := 0
        if FindImage(hwnd, name, &fx, &fy)
            return true
        if A_TickCount >= end
            return false
        Sleep 300
    }
}

; 屬性點視窗（不小心按到會跳出來）擋住畫面 → 按 Esc 關掉
ClosePopups(hwnd, who := "") {
    if !FileExist(ImgPath("popup_stat"))
        return
    pn := PopupName()
    loop 3 {
        MoveMouseAway()
        fx := 0, fy := 0
        if !FindImage(hwnd, pn, &fx, &fy)
            return
        if A_Index = 1
            Log(who "看到屬性點視窗，先關掉")
        PressKey("{Esc}")
        Sleep 600
    }
}

; 在背包裡找圖：回傳 0＝本來就看得到、1＝按背包鍵打開後找到、-1＝找不到（背包維持原狀）
BagFind(hwnd, name, bagKey) {
    MoveMouseAway()
    if WaitImg(hwnd, name, 1500)
        return 0
    PressKey("{" bagKey "}")
    Sleep 1200
    MoveMouseAway()
    if WaitImg(hwnd, name, 2000)
        return 1
    ; 按了還是找不到：背包可能本來就開著、剛剛被關掉了 → 再按一次
    PressKey("{" bagKey "}")
    Sleep 1200
    MoveMouseAway()
    if WaitImg(hwnd, name, 2000)
        return 0
    return -1
}

; 慢慢拖曳（遊戲要看到滑鼠按住移動才算拖曳）
DragItem(x1, y1, x2, y2) {
    MouseMove x1, y1, 0
    Sleep 150
    Click "Down"
    Sleep 200
    MouseMove x1 + 8, y1 + 8, 2
    Sleep 100
    MouseMove x2, y2, 12
    Sleep 250
    Click "Up"
    Sleep 300
    MoveMouseAway()
}

; 角色（畫面正中間）是不是擺攤的樣子：只在中間一小塊找，旁邊別人的攤位不算
ShopOnNow(hwnd) {
    f := ImgPath("shop_on")
    try WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    catch
        return false
    sz := ImgSize(f)
    x1 := w // 2 - 90 - sz.w // 2, y1 := h // 2 - 110 - sz.h // 2
    x2 := w // 2 + 90 + sz.w // 2, y2 := h // 2 + 70 + sz.h // 2
    fx := 0, fy := 0
    try return ImageSearch(&fx, &fy, Max(0, x1), Max(0, y1), Min(w - 1, x2), Min(h - 1, y2), "*" N("Images.Variation", 40) " " f)
    return false
}

; 擺攤：先確認站在空的草坪上，不是就走過去；失敗換一塊草坪再試
DoShop(hwnd, who := "") {
    if !hwnd || !WinExist("ahk_id " hwnd)
        return false
    try {
        if WinGetMinMax("ahk_id " hwnd) = -1 {
            WinRestore("ahk_id " hwnd)
            Sleep 1500
        }
    }
    ; 已經在擺攤就不要再開（再按商店鍵會收攤）
    if FileExist(ImgPath("shop_on")) {
        ActivateGame(hwnd)
        MoveMouseAway()
        Sleep 400
        if ShopOnNow(hwnd) {
            Log(who "已經在擺攤中，不用重擺")
            return true
        }
    }
    move := N("Shop.MoveToGrass", 1) = 1
    res := -1
    loop (move ? 3 : 1) {
        if A_Index > 1 && res = 0              ; 價格視窗有出來＝位置沒問題，不用換地方
            break
        if move {
            ActivateGame(hwnd)
            MoveMouseAway()
            Sleep 400
            ; 開攤前一定要站在空的草坪上：不是就走過去，走到了再確認一次（最多走 3 次）
            tries := A_Index
            loop 4 {
                g := GrabClient(hwnd)
                if !g
                    break
                if OnClearGrass(g) && !(tries > 1 && A_Index = 1) {
                    Log(who "已站在空的草坪上")
                    break
                }
                if A_Index = 4 {
                    Log(who "⚠ 走了 3 次還是沒站到空的草坪")
                    break
                }
                gx := 0, gy := 0
                if !FindGrassSpot(g, (tries - 1) * 2 + A_Index - 1, &gx, &gy) {
                    Log(who "附近找不到空的草坪")
                    break
                }
                Log(who "走到附近空的草坪 " gx "," gy)
                Click(gx " " gy)
                Sleep 3500
                MoveMouseAway()
                Sleep 300
            }
        }
        res := DoShopOnce(hwnd, who)
        if res = 1
            return true
    }
    return false
}

; ---- 草坪判斷（一次截下整個畫面再讀顏色，比較快） ----
GrabClient(hwnd) {
    try WinGetClientPos(&x, &y, &w, &h, "ahk_id " hwnd)
    catch
        return 0
    if w < 100 || h < 100
        return 0
    hdc := DllCall("GetDC", "ptr", 0, "ptr")
    mdc := DllCall("CreateCompatibleDC", "ptr", hdc, "ptr")
    bi := Buffer(40, 0)
    NumPut("uint", 40, bi, 0), NumPut("int", w, bi, 4), NumPut("int", -h, bi, 8)
    NumPut("ushort", 1, bi, 12), NumPut("ushort", 32, bi, 14)
    pBits := 0
    hbm := DllCall("CreateDIBSection", "ptr", mdc, "ptr", bi, "uint", 0, "ptr*", &pBits, "ptr", 0, "uint", 0, "ptr")
    obm := DllCall("SelectObject", "ptr", mdc, "ptr", hbm, "ptr")
    DllCall("BitBlt", "ptr", mdc, "int", 0, "int", 0, "int", w, "int", h, "ptr", hdc, "int", x, "int", y, "uint", 0x00CC0020)
    buf := Buffer(w * h * 4)
    DllCall("RtlMoveMemory", "ptr", buf, "ptr", pBits, "uptr", w * h * 4)
    DllCall("SelectObject", "ptr", mdc, "ptr", obm)
    DllCall("DeleteObject", "ptr", hbm)
    DllCall("DeleteDC", "ptr", mdc)
    DllCall("ReleaseDC", "ptr", 0, "ptr", hdc)
    return {buf: buf, w: w, h: h}
}

; 小區塊平均顏色是不是草（草：暗、偏黃綠、藍很少；石板路：亮、藍比較多；人物：顏色雜）
GrassAt(g, x, y) {
    r := 0, gg := 0, b := 0, n := 0
    for d in [[0, 0], [-3, 0], [3, 0], [0, -2], [0, 2]] {
        px := x + d[1], py := y + d[2]
        if px < 0 || py < 0 || px >= g.w || py >= g.h
            return false
        c := NumGet(g.buf, (py * g.w + px) * 4, "uint")
        r += (c >> 16) & 255, gg += (c >> 8) & 255, b += c & 255, n++
    }
    r //= n, gg //= n, b //= n
    return b < 70 && gg >= b + 22 && (r + gg) // 2 < 140 && r < 160
}

; 一塊區域裡大部分都是草（沒有人、沒有石板路）
AreaGrass(g, x, y, rx, ry) {
    bad := 0
    for dy in [-ry, -ry // 2, 0, ry // 2, ry]
        for dx in [-rx, -rx // 2, 0, rx // 2, rx]
            if !GrassAt(g, x + dx, y + dy) && ++bad > 2
                return false
    return true
}

; 角色（畫面正中間）四周是不是空的草坪
OnClearGrass(g) {
    cx := g.w // 2, cy := g.h // 2 + 5
    bad := 0
    for d in [[-60, 0], [60, 0], [0, -34], [0, 34], [-45, -24], [45, -24], [-45, 24], [45, 24], [-90, 0], [90, 0], [0, 50]]
        if !GrassAt(g, cx + d[1], cy + d[2]) && ++bad > 1
            return false
    return true
}

; 找附近空的草坪（skip：第幾個候選，失敗時換別塊）
FindGrassSpot(g, skip, &gx, &gy) {
    cx := g.w // 2, cy := g.h // 2
    cands := []
    y := Round(g.h * 0.18)
    while y <= Round(g.h * 0.68) {
        x := Round(g.w * 0.15)
        while x <= Round(g.w * 0.80) {
            d := Sqrt((x - cx) ** 2 + ((y - cy) * 2) ** 2)
            if d > 70 && AreaGrass(g, x, y, 55, 30)
                cands.Push([d, x, y])
            x += 30
        }
        y += 24
    }
    if cands.Length = 0
        return false
    ; 由近到遠排序
    loop cands.Length - 1 {
        i := A_Index
        loop cands.Length - i {
            j := A_Index
            if cands[j][1] > cands[j + 1][1] {
                t := cands[j], cands[j] := cands[j + 1], cands[j + 1] := t
            }
        }
    }
    k := Min(cands.Length, 1 + skip * 4)
    gx := cands[k][2], gy := cands[k][3]
    return true
}

DoShopOnce(hwnd, who := "") {
    if !hwnd || !WinExist("ahk_id " hwnd)
        return 0
    for nm in ["shop_item", "shop_price", "shop_ok"] {
        if !FileExist(ImgPath(nm)) {
            Log(who "⚠ 擺攤還沒截好圖（到「⑨ 擺攤」把三張圖都框選好）")
            return 0
        }
    }
    try {
        if WinGetMinMax("ahk_id " hwnd) = -1 {
            WinRestore("ahk_id " hwnd)
            Sleep 1500
        }
    }
    ActivateGame(hwnd)
    MoveMouseAway()
    Sleep 500
    ClosePopups(hwnd, who)
    bagKey := C("Shop.BagKey", "Tab")
    ; 1) 開個人商店
    PressKey("{" C("Shop.Key", "F8") "}")
    Sleep 1500
    ; 2) 背包沒開就打開（按了反而看不到 → 本來就開著，再按一次恢復）
    if BagFind(hwnd, "shop_item", bagKey) < 0 {
        Log(who "背包裡找不到要賣的道具（道具圖不要框到數量數字）")
        PressKey("{Esc}")
        return 0
    }
    ; 3) 把道具拖到「販售」格子 → 等價格視窗
    sx := N("Shop.SlotX", 0), sy := N("Shop.SlotY", 0)
    if sx <= 0 || sy <= 0 {
        Log(who "⚠ 還沒設定販售格子位置（到「⑨ 擺攤」點選位置）")
        PressKey("{Esc}")
        return 0
    }
    ok := false
    loop 2 {
        fx := 0, fy := 0
        if !FindImage(hwnd, "shop_item", &fx, &fy)
            break
        isz := ImgSize(ImgPath("shop_item"))
        DragItem(fx + isz.w // 2, fy + isz.h // 2, sx, sy)
        if WaitImg(hwnd, "shop_price", 2500) {
            ok := true
            break
        }
    }
    if !ok {
        Log(who "道具拖過去沒跳出價格視窗（個人商店沒打開？位置要在草坪上、旁邊不能有人）")
        PressKey("{Esc}")
        return -1
    }
    ; 4) 輸入價格
    fx := 0, fy := 0
    FindImage(hwnd, "shop_price", &fx, &fy)
    sz := ImgSize(ImgPath("shop_price"))
    ; 價格欄在提示字正上方；舊版截的是整條價格欄（比較寬），就直接點中間
    if sz.h > 22 && sz.w > 150
        Click((fx + sz.w // 2) " " (fy + sz.h // 2))
    else
        Click((fx + sz.w // 2) " " (fy - 16))
    Sleep 250
    EnsureEnglish(hwnd)                            ; 中文輸入法打數字會卡住 → 先切英文
    Sleep 200
    PressKey("{End}{BackSpace 15}")
    Sleep 100
    TypeText(C("Shop.Price", "99999999"))
    Sleep 400
    MoveMouseAway()
    ; 5) 一路按確認，直到確認按鈕都消失（價格視窗 → 個人商店 → 再確認）
    ; 價格視窗的確認（字比較大）和個人商店的確認（字比較小）長得不一樣，兩張都找
    oks := [ShopOkName()]
    if FileExist(ImgPath("shop_ok2"))
        oks.Push("shop_ok2")
    clicks := 0
    loop 5 {
        hit := ""
        end := A_TickCount + 1800
        while hit = "" && A_TickCount < end {
            for nm in oks {
                if FindImage(hwnd, nm) {
                    hit := nm
                    break
                }
            }
            if hit = ""
                Sleep 300
        }
        if hit = ""
            break
        ClickImg(hwnd, hit)
        clicks++
        Sleep 1200
    }
    MoveMouseAway()
    Sleep 500
    stillOk := false
    for nm in oks
        if FindImage(hwnd, nm)
            stillOk := true
    if clicks >= 2 && !stillOk {
        Log(who "🏪 擺攤完成（價格 " C("Shop.Price", "99999999") "）")
        return 1
    }
    Log(who "擺攤沒完成（確認按了 " clicks " 次，確認按鈕圖認不到的話請重框）")
    try {
        WinGetClientPos(&dx, &dy, &dw, &dh, "ahk_id " hwnd)
        SaveScreenRegion(dx, dy, dw, dh, ImgPath("debug_shop"))
        Log(who "已存下當時畫面 img\debug_shop.png")
    }
    PressKey("{Esc}")
    Sleep 300
    PressKey("{Esc}")
    return 0
}

TestShop(*) {
    if Running {
        MsgBox "請先按「停止」再測試。", APP, "Icon!"
        return
    }
    GuiToCfg()
    SaveConfig()
    if MsgBox("角色先站到草坪上、旁邊一格沒有人。`n按「確定」後，3 秒內在要測試的遊戲視窗上點一下。", APP, "OKCancel Iconi") != "OK"
        return
    G.Hide()
    Sleep 3000
    hwnd := WinExist("A")
    p := C("Game.ProcessName")
    ok := false
    if hwnd && p != "" && WinGetProcessName("ahk_id " hwnd) = p
        ok := DoShop(hwnd, "[測試] ")
    else
        Log("[測試] 目前不是遊戲視窗，取消")
    G.Show()
    RefreshImgStatus()
    MsgBox ok ? "🏪 擺攤完成！" : "沒有成功，請看下面的紀錄。", APP
}

; 缺少的內建圖片自動從 GitHub 下載（新電腦或新功能用）
EnsureDefaultImages() {
    for name in ["death", "btn_Death_Reconnect", "bless", "skill_soul_off", "skill_soul_off2", "skill_soul_on", "shop_ok2", "fish_on_icon", "server_err"] {
        f := ImgPath(name)
        if FileExist(f)
            continue
        try {
            GetFromRepo("img_default/" name ".png", f, 200)
            if FileGetSize(f) < 100
                FileDelete f
            else
                Log("已下載內建圖片 " name ".png")
        }
    }
}

; 魂體轉換 off 圖示有亮、暗兩種樣子，兩張都找找看
FindSoulOff(hwnd, &fx, &fy, &which) {
    for name in ["skill_soul_off", "skill_soul_off2"] {
        f := ImgPath(name)
        if FileExist(f) && FindImageFile(hwnd, f, &fx, &fy) {
            which := f
            return true
        }
    }
    return false
}

; 點「練功」左邊的 ∞ 圖示開始內建掛機（灰色＝沒開，紅色＝開了）
StartAutoHunt(a) {
    off := TargetImg("AFK.AutoBtn")          ; 灰色 ∞
    on := ImgPath("ingame")                  ; 紅色 ∞
    if !FileExist(off) {
        AccLog(a, "沒有 ∞ 按鈕圖片，略過自動開掛機")
        return false
    }
    ActivateGame(a.hwnd)
    fx := 0, fy := 0
    loop 3 {
        if FileExist(on) && FindImageFile(a.hwnd, on, &fx, &fy) {
            AccLog(a, "內建掛機已經是開啟狀態（紅色 ∞）")
            return true
        }
        end := A_TickCount + 5000
        found := false
        while A_TickCount < end {
            MoveMouseAway()
            if FindImageFile(a.hwnd, off, &fx, &fy) {
                found := true
                break
            }
            Sleep 300
        }
        if !found {
            AccLog(a, "找不到 ∞ 按鈕，可能要重新框選")
            return false
        }
        sz := ImgSize(off)
        Click((fx + sz.w // 2) " " (fy + sz.h // 2))
        Sleep 150
        MoveMouseAway()
        Sleep 1500
        if !FileExist(on) || FindImageFile(a.hwnd, on, &fx, &fy) || !FindImageFile(a.hwnd, off, &fx, &fy) {
            AccLog(a, "已點 ∞，內建掛機啟動")
            return true
        }
    }
    AccLog(a, "點了 ∞ 但看起來沒有變紅，請檢查")
    return false
}

KillAcc(a) {
    if a.hwnd
        try ProcessClose(WinGetPID("ahk_id " a.hwnd))
    if a.pid
        try ProcessClose(a.pid)
    ResetRuntime(a)
    a.nextCheck := A_TickCount + 3000
    AccLog(a, "已關閉遊戲視窗，稍後重開")
}

; 視窗標題加上【名稱】，用來認出是哪個帳號
Tag(a, apply := false) {
    tag := "【" a.name "】"
    if apply && a.hwnd {
        try {
            t := WinGetTitle("ahk_id " a.hwnd)
            if !InStr(t, tag)
                WinSetTitle(t " " tag, "ahk_id " a.hwnd)
        }
    }
    return tag
}

; =====================================================================
;  抓座標 / 框選截圖
; =====================================================================
MakeOverlay(x, y, w, h) {
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
    ov.BackColor := "000000"
    ov.Show("x" x " y" y " w" w " h" h)
    WinSetTransparent 70, "ahk_id " ov.Hwnd
    return ov
}

PickPoint(hwnd) {
    ActivateGame(hwnd)
    WinGetClientPos(&cx, &cy, &cw, &ch, hwnd)
    ov := MakeOverlay(cx, cy, cw, ch)
    CoordMode "ToolTip", "Screen"
    CoordMode "Mouse", "Screen"
    ToolTip "在要點擊的位置按一下滑鼠左鍵`n（按右鍵或 Esc 取消）", cx + 10, cy + 10
    pt := ""
    loop {
        if GetKeyState("Escape", "P") || GetKeyState("RButton", "P")
            break
        if GetKeyState("LButton", "P") {
            MouseGetPos &mx, &my
            KeyWait "LButton"
            if mx >= cx && my >= cy && mx < cx + cw && my < cy + ch
                pt := {x: mx - cx, y: my - cy}
            break
        }
        Sleep 15
    }
    ToolTip
    ov.Destroy()
    CoordMode "Mouse", "Client"
    return pt
}

CaptureRect(hwnd, file) {
    ActivateGame(hwnd)
    WinGetClientPos(&cx, &cy, &cw, &ch, hwnd)
    r := DragSelect(cx, cy, cw, ch, "按住滑鼠左鍵拖曳，框出一小塊「固定不變」的畫面")
    if !r
        return false
    ; 滑鼠移開再截（停在按鈕上，按鈕會變亮，之後就認不到）
    CoordMode "Mouse", "Screen"
    mx := (r.x - cx > 40) ? cx + 3 : cx + cw - 4
    MouseMove mx, cy + ch - 4, 0
    CoordMode "Mouse", "Client"
    Sleep 400
    return SaveScreenRegion(r.x, r.y, r.w, r.h, file)
}

; 從圖片正中間剪一塊存成新檔（按鈕寬度不同時，只比對中間的字）
CropCenterImage(src, dst, cw, ch) {
    sz := ImgSize(src)
    cw := Min(cw, sz.w), ch := Min(ch, sz.h)
    return CropImage(src, dst, (sz.w - cw) // 2, (sz.h - ch) // 2, cw, ch)
}

; 從圖片剪一塊（x, y, w, h）存成新檔
CropImage(src, dst, cx, cy, cw, ch) {
    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(24, 0)
    NumPut("uint", 1, si)
    token := 0, pSrc := 0, pDst := 0, w := 0, h := 0
    DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", si, "ptr", 0)
    DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", src, "ptr*", &pSrc)
    DllCall("gdiplus\GdipGetImageWidth", "ptr", pSrc, "uint*", &w)
    DllCall("gdiplus\GdipGetImageHeight", "ptr", pSrc, "uint*", &h)
    cw := Min(cw, w - cx), ch := Min(ch, h - cy)
    DllCall("gdiplus\GdipCloneBitmapAreaI", "int", cx, "int", cy, "int", cw, "int", ch
        , "int", 0x26200A, "ptr", pSrc, "ptr*", &pDst)
    clsid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "str", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
    ret := pDst ? DllCall("gdiplus\GdipSaveImageToFile", "ptr", pDst, "wstr", dst, "ptr", clsid, "ptr", 0) : -1
    if pDst
        DllCall("gdiplus\GdipDisposeImage", "ptr", pDst)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pSrc)
    DllCall("gdiplus\GdiplusShutdown", "ptr", token)
    return ret = 0
}

; 確認按鈕：截圖比較寬的話，自動剪出中間「確認」兩個字來比對
ShopOkName() {
    src := ImgPath("shop_ok"), dst := ImgPath("shop_ok_c")
    if !FileExist(src)
        return "shop_ok"
    sz := ImgSize(src)
    if sz.w <= 60 && sz.h <= 22
        return "shop_ok"
    if !FileExist(dst) || FileGetTime(dst) < FileGetTime(src) {
        try FileDelete dst
        if !CropCenterImage(src, dst, 40, 16)
            return "shop_ok"
    }
    return "shop_ok_c"
}

SaveScreenRegion(x, y, w, h, file) {
    hdcScreen := DllCall("GetDC", "ptr", 0, "ptr")
    hdcMem := DllCall("CreateCompatibleDC", "ptr", hdcScreen, "ptr")
    hbm := DllCall("CreateCompatibleBitmap", "ptr", hdcScreen, "int", w, "int", h, "ptr")
    obm := DllCall("SelectObject", "ptr", hdcMem, "ptr", hbm, "ptr")
    DllCall("BitBlt", "ptr", hdcMem, "int", 0, "int", 0, "int", w, "int", h
        , "ptr", hdcScreen, "int", x, "int", y, "uint", 0x00CC0020 | 0x40000000)
    DllCall("SelectObject", "ptr", hdcMem, "ptr", obm)
    DllCall("DeleteDC", "ptr", hdcMem)
    DllCall("ReleaseDC", "ptr", 0, "ptr", hdcScreen)

    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(24, 0)
    NumPut("uint", 1, si)
    token := 0, pBitmap := 0
    DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", si, "ptr", 0)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "ptr", hbm, "ptr", 0, "ptr*", &pBitmap)
    clsid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "str", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
    ret := DllCall("gdiplus\GdipSaveImageToFile", "ptr", pBitmap, "wstr", file, "ptr", clsid, "ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pBitmap)
    DllCall("gdiplus\GdiplusShutdown", "ptr", token)
    DllCall("DeleteObject", "ptr", hbm)
    return ret = 0
}

; =====================================================================
;  共用工具
; =====================================================================
ImgPath(name) => IMG_DIR "\" name ".png"

; ---------------- 線上更新 ----------------
; 從 GitHub 下載：輪流試 3 個網址（各試 2 次），有些網路連 raw.githubusercontent.com 時好時壞
; cdnPath：jsDelivr 會快取舊檔，所以 exe 另外放一份「每版不同檔名」的 dl/gtt_版本.exe 給它
GetFromRepo(path, dest, minSize := 1, cdnPath := "") {
    urls := [UPDATE_BASE path
        , "https://github.com/nook21ic1/nook21ic-lineageR/raw/main/" path
        , "https://cdn.jsdelivr.net/gh/nook21ic1/nook21ic-lineageR@main/" (cdnPath != "" ? cdnPath : path)]
    for url in urls {
        loop 2 {
            try {
                try FileDelete dest
                Download(url "?t=" A_Now A_TickCount, dest)
                if FileExist(dest) && FileGetSize(dest) >= minSize
                    return true
            }
            Sleep 1500
        }
    }
    try FileDelete dest
    return false
}
CheckUpdate(silent := true) {
    tmp := A_Temp "\gtt_version.json"
    try {
        if !GetFromRepo("version.json", tmp, 10)
            throw Error("download")
        txt := FileRead(tmp, "UTF-8")
    } catch {
        if !silent
            MsgBox "沒辦法連到更新伺服器，請確認網路後再試。", APP, "Icon!"
        return
    }
    if !RegExMatch(txt, '"version"\s*:\s*"([\d.]+)"', &m) {
        if !silent
            MsgBox "更新資訊讀取失敗，請稍後再試。", APP, "Icon!"
        return
    }
    remote := m[1]
    if VerCompare(remote, APP_VERSION) <= 0 {
        if !silent
            MsgBox "目前已經是最新版本 v" APP_VERSION "。", APP, "Iconi"
        return
    }
    notes := ""
    if RegExMatch(txt, 's)"notes"\s*:\s*\[(.*?)\]', &n) {
        pos := 1
        while pos := RegExMatch(n[1], '"((?:[^"\\]|\\.)*)"', &q, pos) {
            notes .= "・" q[1] "`n"
            pos += q.Len
        }
    }
    Log("發現新版本 v" remote)
    if MsgBox("有新版本 v" remote "（目前 v" APP_VERSION "）`n`n" notes "`n要現在更新嗎？更新完程式會自動重新開啟，設定和帳號都會保留。", APP, "YesNo Iconi 262144") != "Yes"
        return
    DoUpdate(remote)
}

DoUpdate(remote) {
    if !A_IsCompiled {
        MsgBox "目前執行的是 .ahk 版本，請改用 .exe 才能自動更新。", APP, "Icon!"
        return
    }
    newExe := A_ScriptDir "\update_new.exe"
    try FileDelete newExe
    SetStatus("下載新版本中…")
    got := GetFromRepo("%E6%8E%9B%E5%A4%A9%E5%A0%82%E8%87%AA%E5%8B%95%E7%99%BB%E5%85%A5.exe", newExe, 300000, "dl/gtt_" remote ".exe")
    lastErr := got ? "" : "三個網址都下載失敗"
    if !got {
        Log("下載新版本失敗：" lastErr)
        MsgBox "下載新版本失敗（三個下載網址都連不上），請過幾分鐘再按一次「檢查更新」。", APP, "Icon!"
        return
    }
    ok := false
    try {
        f := FileOpen(newExe, "r")
        buf := Buffer(2)
        f.RawRead(buf, 2)
        f.Close()
        ok := FileGetSize(newExe) > 300000 && NumGet(buf, 0, "UShort") = 0x5A4D   ; "MZ"
    }
    if !ok {
        try FileDelete newExe
        MsgBox "下載的檔案不完整，請稍後再試。", APP, "Icon!"
        return
    }
    if Running
        StopMonitor()
    GuiToCfg()
    SaveConfig()
    Log("更新到 v" remote "，程式即將重新開啟")
    Run '"' newExe '" /finishupdate "' A_ScriptFullPath '"'
    ExitApp
}

CleanupUpdateFile() {
    f := A_ScriptDir "\update_new.exe"
    if A_IsCompiled && FileExist(f) && A_ScriptFullPath != f
        try FileDelete f
}

; ---------------- 定時按鍵 ----------------
; 定時按鍵開關：不用開監控也能用（會用視窗標題的【名稱】找到帳號）
ToggleTimers() {
    global TimersOn, TimerNext
    TimersOn := !TimersOn
    if TimersOn {
        GuiToCfg()
        SaveConfig()
        TimerNext := Map()
        BtnTimers.Text := "■ 停止定時按鍵"
        Log("▶ 定時按鍵開始")
        if !Running
            SetTimer TimerOnlyTick, 1000
    } else {
        BtnTimers.Text := "▶ 開始定時按鍵"
        SetTimer TimerOnlyTick, 0
        Log("■ 定時按鍵停止")
    }
}

; 套用「定時按鍵 開／關」的快捷鍵（可自訂，預設 F1）
ApplyTimerHotkey(fromGui := false) {
    global TimerHkNow
    k := Trim(fromGui ? TimerHkBox.Text : C("Timers.Hotkey", "F1"))
    if k = "" || k = TimerHkNow
        return
    if k = "F12" || k = "$F12" {
        if fromGui
            Log("F12 已經是「停止監控」，定時按鍵請換別的鍵")
        return
    }
    try {
        Hotkey "$" k, (*) => ToggleTimers(), "On"
    } catch {
        return                              ; 還沒打完或不是有效的鍵，先不套用
    }
    if TimerHkNow != ""
        try Hotkey "$" TimerHkNow, "Off"
    TimerHkNow := k
    CFG["Timers.Hotkey"] := k
    if fromGui {
        SaveConfig()
        Log("定時按鍵的開／關快捷鍵改成：" k)
    }
}

; 沒開監控時，單獨跑定時按鍵
TimerOnlyTick() {
    global Busy
    if Running || Busy || !TimersOn
        return
    if WinActive("ahk_id " G.Hwnd) && A_TimeIdlePhysical < 3000
        return
    Busy := true
    try RunDueTimer()
    catch as e {
        if e.Message != "STOPPED"
            Log("錯誤：" e.Message)
    }
    Busy := false
}

; 找一個時間到的規則執行（一次只做一個）；單點的規則優先，長壓的規則其次。有執行就回傳 true
RunDueTimer() {
    global TimerNext
    if LaunchingAcc               ; 有帳號正在登入時先不按，避免干擾
        return false
    for wantHold in [false, true] {
        loop 8 {
            ri := A_Index
            r := TimerRule(ri)
            if !r || (r.hold > 0) != wantHold
                continue
            for a in Accounts {
                if !TimerAccountOk(a, r)
                    continue
                id := ri "|" a.name
                now := A_TickCount
                if !TimerNext.Has(id) {
                    TimerNext[id] := now + r.iv * 1000      ; 第一次：等一個間隔後才按
                    continue
                }
                if now < TimerNext[id]
                    continue
                cut := DoTimerKey(a, r.key, r.hold, ri)
                ; 長壓被別的視窗插隊 → 按完馬上回來繼續壓，不用再等間隔
                TimerNext[id] := cut ? A_TickCount : A_TickCount + r.iv * 1000
                return true
            }
        }
    }
    return false
}

TimerRule(ri) {
    k := "Timer" ri
    if N(k ".Enabled") != 1
        return 0
    key := Trim(C(k ".Key"))
    if key = ""
        return 0
    return {key: key, iv: Max(1, N(k ".Interval", 60)), hold: N(k ".Hold", 0), who: Trim(C(k ".Account", "全部"))}
}

TimerAccountOk(a, r) {
    if !(r.who = "" || r.who = "全部" || r.who = a.name)
        return false
    if !Running                                   ; 沒開監控：用標題【名稱】找視窗
        return a.enabled && FindAccWindow(a)
    if !a.enabled || !a.afk || !a.hwnd || !WinExist("ahk_id " a.hwnd)
        return false
    return r.who = "" || r.who = "全部" || r.who = a.name
}

; 除了 exceptRi 這條規則以外，有沒有別的規則時間到了
TimerDueExcept(exceptRi) {
    now := A_TickCount
    loop 8 {
        ri := A_Index
        if ri = exceptRi
            continue
        r := TimerRule(ri)
        if !r
            continue
        for a in Accounts
            if TimerAccountOk(a, r) && TimerNext.Has(ri "|" a.name) && now >= TimerNext[ri "|" a.name]
                return true
    }
    return false
}

; 長壓的送鍵方式：有些遊戲只認掃描碼（跟實體鍵盤一樣的訊號）
HoldKey(name, down) {
    mode := C("Timers.HoldMode", "掃描碼")
    if mode = "掃描碼" {
        vk := GetKeyVK(name), sc := GetKeySC(name)
        if vk && sc {
            flags := 0x8 | (sc > 0xFF ? 0x1 : 0) | (down ? 0 : 0x2)   ; SCANCODE / EXTENDED / KEYUP
            DllCall("keybd_event", "uchar", vk, "uchar", sc & 0xFF, "uint", flags, "uptr", 0)
            return
        }
    }
    k := "{" name (down ? " down}" : " up}")
    if mode = "SendInput"
        SendInput(k)
    else
        PressKey(k)
}

TestHold(*) {
    GuiToCfg()
    SaveConfig()
    key := ""
    loop 8 {
        if N("Timer" A_Index ".Enabled") = 1 && N("Timer" A_Index ".Hold", 0) > 0 {
            key := Trim(C("Timer" A_Index ".Key"))
            break
        }
    }
    if key = ""
        key := "F10"
    RegExMatch(key, "^[\^+!#]*(.+)$", &m)
    name := m[1]
    if MsgBox("用「" C("Timers.HoldMode", "掃描碼") "」方式長壓 " name " 5 秒。`n按「確定」後，3 秒內點一下要測試的遊戲視窗。", APP, "OKCancel Iconi") != "OK"
        return
    G.Hide()
    Sleep 3000
    hwnd := WinExist("A")
    HoldKey(name, true)
    end := A_TickCount + 5000
    while A_TickCount < end && WinActive("ahk_id " hwnd) {
        Sleep 50
        HoldKey(name, true)
    }
    HoldKey(name, false)
    G.Show()
    Log("測試長壓：" C("Timers.HoldMode", "掃描碼") " 方式長壓 " name)
    MsgBox "測試完成。角色有一直動作嗎？`n沒有的話，換另一種「長壓方式」再測一次。", APP
}

DoTimerKey(a, key, hold, ri := 0) {
    hwnd := a.hwnd
    wasMin := false
    try wasMin := (WinGetMinMax("ahk_id " hwnd) = -1)
    if wasMin {
        try WinRestore("ahk_id " hwnd)
        Sleep 1000                     ; 剛打開的視窗等一下再按
    }
    ; 切到這個視窗，確認真的在最前面才按
    ok := false
    loop 3 {
        try {
            WinActivate("ahk_id " hwnd)
            WinWaitActive("ahk_id " hwnd, , 2)
        }
        if WinActive("ahk_id " hwnd) {
            ok := true
            break
        }
        Sleep 500
    }
    if !ok {
        AccLog(a, "定時按鍵：沒辦法切換到這個視窗，這次跳過")
        if wasMin && !a.noMin
            try WinMinimize("ahk_id " hwnd)
        return false
    }
    Sleep 400
    RegExMatch(key, "^([\^+!#]*)(.+)$", &m)
    modsStr := m[1], name := m[2]
    mods := ""
    if InStr(modsStr, "^")
        mods .= "{Ctrl down}"
    if InStr(modsStr, "+")
        mods .= "{Shift down}"
    if InStr(modsStr, "!")
        mods .= "{Alt down}"
    if hold > 0 {
        ; 長壓：跟手指按住一樣，持續送「按下」，時間到才放開
        if mods != ""
            PressKey(mods)
        HoldKey(name, true)
        start := A_TickCount
        end := start + hold * 1000
        why := ""
        while A_TickCount < end {
            Sleep 50
            if !TimersOn {
                why := "，已停止"
                break
            }
            if ri && TimerDueExcept(ri) {           ; 別的規則時間到了 → 先放開，等一下再回來繼續
                why := "，先去按別的視窗"
                break
            }
            if !WinActive("ahk_id " hwnd) {
                try WinActivate("ahk_id " hwnd)
                Sleep 150
                if !WinActive("ahk_id " hwnd) {
                    why := "，視窗被切走了"
                    break
                }
            }
            HoldKey(name, true)
        }
        HoldKey(name, false)
        if mods != ""
            PressKey(StrReplace(mods, " down}", " up}"))
        AccLog(a, "定時按鍵：長壓 " key " " Round((A_TickCount - start) / 1000) " 秒" why)
        cut := (why = "，先去按別的視窗")
    } else {
        PressKey(mods "{" name " down}")
        Sleep 80
        PressKey("{" name " up}" StrReplace(mods, " down}", " up}"))
        AccLog(a, "定時按鍵：按 " key)
    }
    if wasMin && !a.noMin {
        Sleep 400
        try WinMinimize("ahk_id " hwnd)
    }
    return IsSet(cut) ? cut : false
}

; ---------------- 維護時間 ----------------
InMaint() {
    if N("Maint.Enabled") != 1
        return false
    s := ParseHM(C("Maint.Start", "18:10")), e := ParseHM(C("Maint.End", "18:20"))
    if s < 0 || e < 0
        return false
    e += N("Maint.After", 3)
    if e < s
        e += 1440
    now := A_Hour * 60 + A_Min
    return (now >= s && now < e) || (now + 1440 >= s && now + 1440 < e)
}

ParseHM(t) {
    if !RegExMatch(t, "^\s*(\d{1,2})[:：](\d{2})\s*$", &m)
        return -1
    return Integer(m[1]) * 60 + Integer(m[2])
}

; ---------------- 設定精靈 ----------------
RunWizard(*) {
    if Running {
        MsgBox "請先按「停止」再使用設定精靈。", APP, "Icon!"
        return
    }
    GuiToCfg()
    G.Hide()
    done := false
    try {
        WizardSteps()
        done := true
    } catch as e {
        if e.Message != "WIZ_CANCEL"
            MsgBox "設定精靈發生錯誤：" e.Message, APP, "Icon!"
    }
    CfgToGui()
    ToggleLauncher()
    RefreshImgStatus()
    SaveConfig()
    G.Show()
    if done
        MsgBox "設定精靈完成，設定已儲存！`n`n最後一步：到「③ 帳號清單」按「＋ 新增」把帳號加進去，`n再按下方的「▶ 開始掛機監控」就可以了。", APP, "Iconi"
}

WizAsk(step, msg) {
    r := MsgBox("【第 " step " 步】`n`n" msg "`n`n按「是」：準備好了，開始`n按「否」：跳過這一步`n按「取消」：結束設定精靈", APP " - 設定精靈", "YesNoCancel Iconi 262144")
    if r = "Cancel"
        throw Error("WIZ_CANCEL")
    return r = "Yes"
}

WizTell(msg) {
    if MsgBox(msg "`n`n按「確定」後開始框選。", APP " - 設定精靈", "OKCancel Iconi 262144") = "Cancel"
        throw Error("WIZ_CANCEL")
}

; 在遊戲視窗框一顆按鈕：存圖片＋記中心座標到 CFG
WizTarget(prefix) {
    hwnd := AnyGameWindow()
    if !hwnd
        return false
    ActivateGame(hwnd)
    WinGetClientPos(&cx, &cy, &cw, &ch, hwnd)
    r := DragSelect(cx, cy, cw, ch, "用滑鼠框住按鈕（框剛好包住按鈕就好）")
    if r && SaveScreenRegion(r.x, r.y, r.w, r.h, TargetImg(prefix)) {
        CFG[prefix "X"] := String(r.x - cx + r.w // 2)
        CFG[prefix "Y"] := String(r.y - cy + r.h // 2)
        return true
    }
    return false
}

WizMarker(name) {
    hwnd := AnyGameWindow()
    return hwnd ? CaptureRect(hwnd, ImgPath(name)) : false
}

WizardSteps() {
    ; 0) 登入器路徑
    exe := C("Game.GameExe")
    if exe = "" || !FileExist(exe) {
        MsgBox "先選擇登入器，也就是遊戲資料夾裡的 Login.exe。", APP " - 設定精靈", "Iconi 262144"
        f := FileSelect(1 | 32, , "選擇登入器 Login.exe", "程式 (*.exe; *.lnk)")
        if f = ""
            throw Error("WIZ_CANCEL")
        exe := FixExePath(f)
        CFG["Game.GameExe"] := exe
    }
    exe := FixExePath(exe)
    SplitPath exe, &exeName, &dir
    CFG["Game.UseLauncher"] := "1"
    CFG["Launcher.ProcessName"] := exeName
    if !UsableWindowOf(exeName) {
        Run('"' exe '"', dir)
        end := A_TickCount + 60000
        while !UsableWindowOf(exeName) && A_TickCount < end
            Sleep 500
    }

    ; 1) 開始
    if WizAsk(1, "登入器已經打開了。`n請等下面的更新進度條跑完、「開始」按鈕可以按的時候，再按「是」，`n然後用滑鼠框住紅色的「開始」按鈕。") {
        try WinActivate("ahk_exe " exeName)
        Sleep 300
        r := CaptureTargetAny(TargetImg("Launcher.Step1"))
        if r {
            CFG["Launcher.Step1X"] := String(r.x), CFG["Launcher.Step1Y"] := String(r.y)
            CFG["Launcher.Step1Proc"] := r.proc, CFG["Launcher.Step1Double"] := "0"
        }
    }

    ; 2) 選伺服器
    if WizAsk(2, "請你「自己」按一下登入器的「開始」。`n等「選擇伺服器」視窗跳出來，再按「是」，`n然後框住你要進的伺服器（例如「焰魂(New)」）。") {
        r := CaptureTargetAny(TargetImg("Launcher.Step2"))
        if r {
            CFG["Launcher.Step2X"] := String(r.x), CFG["Launcher.Step2Y"] := String(r.y)
            CFG["Launcher.Step2Proc"] := r.proc
        }
    }

    ; 3) 認識遊戲視窗
    if MsgBox("【第 3 步】`n`n請你「自己」點伺服器進入遊戲，等遊戲視窗打開（看到同意書）。`n準備好按「確定」。", APP " - 設定精靈", "OKCancel Iconi 262144") = "Cancel"
        throw Error("WIZ_CANCEL")
    if C("Game.ProcessName") = "" || !AnyGameWindow() {
        MsgBox "接著請在「遊戲視窗」上點一下，讓程式認識遊戲。", APP " - 設定精靈", "Iconi 262144"
        p := PickWindowProcess()
        if p != ""
            CFG["Game.ProcessName"] := p
    }
    if !AnyGameWindow() {
        MsgBox "找不到遊戲視窗，設定精靈先結束。`n請確認遊戲有開著，再重新執行精靈。", APP, "Icon! 262144"
        throw Error("WIZ_CANCEL")
    }

    ; 4) 同意書
    if WizAsk(4, "遊戲停在「天堂使用者同意書」畫面時按「是」。`n先框住最上面的標題字「天堂使用者同意書」（只框文字就好）。") {
        WizMarker("agree")
        WizTell("再框住紅色的「同意」按鈕。")
        WizTarget("Login.Agree")
    }

    ; 5) 登入畫面
    if WizAsk(5, "請你「自己」按「同意」，到登入畫面後按「是」。`n先框住「[輸入帳號/密碼]」那一小塊（讓程式認得這是登入畫面）。") {
        WizMarker("login")
        WizTell("框住「帳號」輸入框（寫著 請輸入ID 的那格）。")
        WizTarget("Login.User")
        WizTell("框住「密碼」輸入框（帳號右邊那格）。")
        WizTarget("Login.Pass")
        WizTell("框住紅色的「入場」按鈕。")
        WizTarget("Login.LoginBtn")
    }

    ; 6) 選角色
    if WizAsk(6, "請你「自己」輸入帳號密碼登入，到「選角色」畫面後按「是」。`n先在要登入的角色上「點一下」（用位置記，所以每個帳號都適用）。") {
        hwnd := AnyGameWindow()
        pt := PickPoint(hwnd)
        if pt {
            CFG["Login.CharX"] := String(pt.x), CFG["Login.CharY"] := String(pt.y)
            try FileDelete TargetImg("Login.Char")
        }
        WizTell("再框住選角畫面的「入場」按鈕。")
        WizTarget("Login.StartBtn")
    }

    ; 7) 遊戲中：∞ 掛機按鈕
    if WizAsk(7, "請你「自己」進入遊戲並按 Home（先「不要」點 ∞）。`n然後按「是」，框住「練功」左邊「灰色」的 ∞ 按鈕。") {
        WizTell("框住灰色的 ∞ 按鈕（只框按鈕本身）。")
        WizTarget("AFK.AutoBtn")
        if MsgBox("請你「自己」點一下 ∞，讓它變成紅色。`n變紅後按「確定」，再框住「紅色」的 ∞。", APP " - 設定精靈", "OKCancel Iconi 262144") = "Cancel"
            throw Error("WIZ_CANCEL")
        WizMarker("ingame")
    }
}

; 確保路徑是 .exe 或捷徑；選到 Login.cfg / 沒副檔名的 Login 時，自動改成同名的 Login.exe
FixExePath(p) {
    if p = ""
        return ""
    SplitPath p, , &dir, &ext, &noext
    if ext = "exe" || ext = "lnk"
        return p
    cand := dir "\" noext ".exe"
    if FileExist(cand)
        return cand
    if FileExist(p ".exe")
        return p ".exe"
    return ""
}

AnyGameWindow() {
    p := C("Game.ProcessName")
    if p = ""
        return 0
    for h in WinGetList("ahk_exe " p)
        if IsMainWindow(h)
            return h
    return 0
}

ActivateGame(hwnd) {
    if WinGetMinMax("ahk_id " hwnd) = -1
        WinRestore("ahk_id " hwnd)
    if !WinActive("ahk_id " hwnd) {
        WinActivate("ahk_id " hwnd)
        WinWaitActive("ahk_id " hwnd, , 3)
        Sleep 300
    }
}

FindImage(hwnd, name, &fx := 0, &fy := 0) {
    file := ImgPath(name)
    if !FileExist(file) || !hwnd
        return false
    try {
        WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
        return ImageSearch(&fx, &fy, 0, 0, w, h, "*" N("Images.Variation", 40) " " file)
    }
    return false
}

; 先用按鈕圖片在「目前視窗」裡找（最多等 waitMs），找到就點圖片正中間；找不到才用座標
ClickTarget(prefix, count := 1, waitMs := 0) {
    file := TargetImg(prefix)
    if FileExist(file) {
        hwnd := WinExist("A")
        MoveMouseAway()
        end := A_TickCount + waitMs
        fx := 0, fy := 0
        loop {
            if hwnd && FindImageFile(hwnd, file, &fx, &fy) {
                sz := ImgSize(file)
                Click((fx + sz.w // 2) " " (fy + sz.h // 2) " " count)
                Sleep 150
                MoveMouseAway()
                return true
            }
            if A_TickCount >= end
                break
            Wait(300)
        }
    }
    return ClickAt(prefix, count)
}

FindImageFile(hwnd, file, &fx, &fy) {
    try {
        WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
        return ImageSearch(&fx, &fy, 0, 0, w, h, "*" N("Images.Variation", 40) " " file)
    }
    return false
}

ImgSize(file) {
    static cache := Map()
    t := FileGetTime(file)
    if cache.Has(file) && cache[file].t = t
        return cache[file]
    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(24, 0)
    NumPut("uint", 1, si)
    token := 0, pBmp := 0, w := 0, h := 0
    DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", si, "ptr", 0)
    DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", file, "ptr*", &pBmp)
    DllCall("gdiplus\GdipGetImageWidth", "ptr", pBmp, "uint*", &w)
    DllCall("gdiplus\GdipGetImageHeight", "ptr", pBmp, "uint*", &h)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pBmp)
    DllCall("gdiplus\GdiplusShutdown", "ptr", token)
    r := {w: w, h: h, t: t}
    cache[file] := r
    return r
}

ClickAt(prefix, count := 1) {
    x := N(prefix "X", 0), y := N(prefix "Y", 0)
    if x <= 0 || y <= 0
        return false
    Click(x " " y " " count)
    Sleep 150
    MoveMouseAway()
    return true
}

; 把滑鼠移到目前視窗的左上角，避免游標停在按鈕上讓按鈕變色、圖片認不到
MoveMouseAway() {
    try MouseMove 3, 3, 0
}

PressKey(keys) {
    switch C("Input.SendMode", "Event") {
        case "Input": SendInput(keys)
        case "Play":  SendPlay(keys)
        default:      SendEvent(keys)
    }
}

TypeText(s) {
    if s = ""
        return
    switch C("Input.SendMode", "Event") {
        case "Input": SendInput("{Text}" s)
        case "Play":  SendPlay("{Raw}" s)
        default:      SendEvent("{Raw}" s)
    }
}

Wait(ms) {
    end := A_TickCount + ms
    while A_TickCount < end {
        if !Running && !Testing
            throw Error("STOPPED")
        Sleep 100
    }
}

C(key, default := "") {
    return CFG.Has(key) && CFG[key] != "" ? CFG[key] : default
}

N(key, default := 0) {
    v := C(key, "")
    return (v = "" || !IsNumber(v)) ? default : Integer(v)
}

; =====================================================================
;  設定檔讀寫（密碼用 Windows DPAPI 加密）
; =====================================================================
LoadConfig() {
    for k, v in DEFAULTS
        CFG[k] := v
    if FileExist(CFG_FILE) {
        section := ""
        for line in StrSplit(FileRead(CFG_FILE, "UTF-8"), "`n", "`r") {
            line := Trim(line)
            if line = "" || SubStr(line, 1, 1) = ";"
                continue
            if RegExMatch(line, "^\[(.+)\]$", &m) {
                section := m[1]
                continue
            }
            if p := InStr(line, "=") {
                k := section "." Trim(SubStr(line, 1, p - 1))
                v := Trim(SubStr(line, p + 1))
                if SubStr(v, 1, 6) = "dpapi:"
                    v := DpapiDecrypt(SubStr(v, 7))
                CFG[k] := v
            }
        }
    }
    if C("Fish.CheckSec") = "60"                 ; 舊預設 60 秒 → 改成 15 分鐘
        CFG["Fish.CheckSec"] := "900"
    ; 舊版只有一個「開始遊戲按鈕」→ 搬到第 1 步
    if C("Launcher.Step1X") = "" && C("Launcher.StartBtnX") != "" {
        CFG["Launcher.Step1X"] := C("Launcher.StartBtnX")
        CFG["Launcher.Step1Y"] := C("Launcher.StartBtnY")
    }
    loop N("Accounts.Count", 0) {
        s := "Account" A_Index "."
        u := C(s "Username")
        if u = ""
            continue
        Accounts.Push(NewAcc(C(s "Name", u), u, C(s "Password"), N(s "Enabled", 1), C(s "CharX"), C(s "CharY"), N(s "Priority", 0), N(s "Soul", 0), N(s "Hunt", 1), N(s "NoMinimize", 0), N(s "DeathWatch", 0), C(s "Bless", ""), N(s "Fish", 0), N(s "Shop", 0)))
    }
    ; 舊版單帳號設定自動搬過來
    if Accounts.Length = 0 && C("Account.Username") != ""
        Accounts.Push(NewAcc(C("Account.Username"), C("Account.Username"), C("Account.Password")))
}

SaveConfig() {
    secs := Map(), order := []
    for f in Fields {
        parts := StrSplit(f.key, ".")
        v := CFG.Has(f.key) ? CFG[f.key] : ""
        if !secs.Has(parts[1]) {
            secs[parts[1]] := ""
            order.Push(parts[1])
        }
        secs[parts[1]] .= parts[2] "=" v "`r`n"
    }
    txt := "; 掛天堂 自動登入 設定檔（請用程式介面修改）`r`n"
    for s in order
        txt .= "`r`n[" s "]`r`n" secs[s]
    txt .= "`r`n[Accounts]`r`nCount=" Accounts.Length "`r`n"
    for i, a in Accounts {
        enc := a.pass = "" ? "" : DpapiEncrypt(a.pass)
        txt .= "`r`n[Account" i "]`r`nName=" a.name "`r`nUsername=" a.user
            . "`r`nPassword=" (enc != "" ? "dpapi:" enc : a.pass)
            . "`r`nEnabled=" a.enabled "`r`nPriority=" (a.prio ? 1 : 0) "`r`nSoul=" (a.soul ? 1 : 0) "`r`nHunt=" (a.hunt ? 1 : 0) "`r`nNoMinimize=" (a.noMin ? 1 : 0) "`r`nDeathWatch=" (a.deathWatch ? 1 : 0) "`r`nBless=" a.bless "`r`nFish=" (a.fish ? 1 : 0) "`r`nShop=" (a.shop ? 1 : 0) "`r`nCharX=" a.charX "`r`nCharY=" a.charY "`r`n"
    }
    try {
        fo := FileOpen(CFG_FILE, "w", "UTF-8")
        fo.Write(txt)
        fo.Close()
    } catch as e {
        Log("設定存檔失敗：" e.Message)
    }
}

DpapiEncrypt(str) {
    bin := Buffer(StrPut(str, "UTF-16") * 2)
    StrPut(str, bin, "UTF-16")
    inBlob := Buffer(A_PtrSize * 2, 0), outBlob := Buffer(A_PtrSize * 2, 0)
    NumPut("uint", bin.Size, inBlob, 0)
    NumPut("ptr", bin.Ptr, inBlob, A_PtrSize)
    if !DllCall("crypt32\CryptProtectData", "ptr", inBlob, "ptr", 0, "ptr", 0, "ptr", 0, "ptr", 0, "uint", 0, "ptr", outBlob)
        return ""
    cb := NumGet(outBlob, 0, "uint"), p := NumGet(outBlob, A_PtrSize, "ptr")
    chars := 0
    DllCall("crypt32\CryptBinaryToStringW", "ptr", p, "uint", cb, "uint", 0x40000001, "ptr", 0, "uint*", &chars)
    out := Buffer(chars * 2)
    DllCall("crypt32\CryptBinaryToStringW", "ptr", p, "uint", cb, "uint", 0x40000001, "ptr", out, "uint*", &chars)
    DllCall("LocalFree", "ptr", p)
    return StrGet(out, "UTF-16")
}

DpapiDecrypt(b64) {
    cb := 0
    if !DllCall("crypt32\CryptStringToBinaryW", "str", b64, "uint", 0, "uint", 1, "ptr", 0, "uint*", &cb, "ptr", 0, "ptr", 0)
        return ""
    bin := Buffer(cb)
    DllCall("crypt32\CryptStringToBinaryW", "str", b64, "uint", 0, "uint", 1, "ptr", bin, "uint*", &cb, "ptr", 0, "ptr", 0)
    inBlob := Buffer(A_PtrSize * 2, 0), outBlob := Buffer(A_PtrSize * 2, 0)
    NumPut("uint", cb, inBlob, 0)
    NumPut("ptr", bin.Ptr, inBlob, A_PtrSize)
    if !DllCall("crypt32\CryptUnprotectData", "ptr", inBlob, "ptr", 0, "ptr", 0, "ptr", 0, "ptr", 0, "uint", 0, "ptr", outBlob)
        return ""
    p := NumGet(outBlob, A_PtrSize, "ptr")
    s := StrGet(p, "UTF-16")
    DllCall("LocalFree", "ptr", p)
    return s
}
