Unicode true
RequestExecutionLevel user
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!include "FileFunc.nsh"
Var UpdateMode
Var ExistingDir
Var Wizard
Var DesktopLink
!define app "Transcriber"
!define executable "$INSTDIR\transcriber.exe"
!define uninstallKey "Software\Microsoft\Windows\CurrentVersion\Uninstall\Transcriber"
!define appKey "Software\Classes\Applications\transcriber.exe"
!define audioKey "Software\Classes\Transcriber.Audio"
!define folder "$LOCALAPPDATA\Programs\Transcriber"
!define MUI_ICON "${ICON_FILE}"
!define MUI_UNICON "${ICON_FILE}"
Name "${app}"
OutFile "${OUTPUT_FILE}"
InstallDir "${folder}"
ShowInstDetails nevershow
ShowUninstDetails nevershow
BrandingText "Transcriber ${APP_VERSION}"
AutoCloseWindow true
Page instfiles
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "German"

LangString CloseApp ${LANG_ENGLISH} "Quit Transcriber, then try again."
LangString CloseApp ${LANG_GERMAN} "Beende Transcriber und versuche es erneut."
LangString WrongSystem ${LANG_ENGLISH} "Transcriber requires 64-bit Windows 11."
LangString WrongSystem ${LANG_GERMAN} "Transcriber benötigt Windows 11 mit 64 Bit."
LangString SetupError ${LANG_ENGLISH} "Could not start Transcriber Setup. Close Transcriber and try again."
LangString SetupError ${LANG_GERMAN} "Transcriber Setup konnte nicht starten. Beende Transcriber und versuche es erneut."

; One archived copy. The temporary launch and the installed app both come
; directly from the installer, never from a directory modified by the UI.
Function ExtractBundle
  File /r "${BUNDLE}\*.*"
FunctionEnd

; CreateProcess gives us a lifetime handle. A closed or crashed wizard
; cannot strand setup waiting for a file that will never arrive.
Function StartWizard
  ClearErrors
  InitPluginsDir
  IfErrors error
  SetOutPath "$PLUGINSDIR\wizard"
  IfErrors error
  Call ExtractBundle
  Rename "$OUTDIR\transcriber.exe" "$OUTDIR\TranscriberSetup.exe"
  IfErrors error
  StrCpy $3 0
  StrCmp $ExistingDir "" +2
  StrCpy $3 1
  StrCpy $4 '"$OUTDIR\TranscriberSetup.exe" --install-wizard ${APP_VERSION} "$INSTDIR" $3'
  ; NSIS runs as a 32-bit process. STARTUPINFOW and PROCESS_INFORMATION.
  System::Alloc 68
  Pop $0
  StrCmp $0 0 error
  System::Call '*$0(i 68)'
  System::Alloc 16
  Pop $1
  StrCmp $1 0 freeStartup
  System::Call 'kernel32::CreateProcessW(w "$OUTDIR\TranscriberSetup.exe", w r4, p 0, p 0, i 0, i 0, p 0, p 0, p r0, p r1) i.r2'
  freeStartup:
  System::Free $0
  StrCmp $1 0 error
  StrCmp $2 0 failed
  System::Call '*$1(p.r2, p.r3)'
  System::Free $1
  System::Call 'kernel32::CloseHandle(p r3)'
  StrCpy $Wizard $2

  waitForChoice:
    System::Call 'kernel32::WaitForSingleObject(p $Wizard, i 120) i.r0'
    StrCmp $0 258 running
    System::Call 'kernel32::GetExitCodeProcess(p $Wizard, *i .r1)'
    System::Call 'kernel32::CloseHandle(p $Wizard)'
    StrCpy $Wizard ""
    StrCmp $1 0 cancelled error
  running:
    IfFileExists "$OUTDIR\install.ini" 0 waitForChoice
    ReadINIStr $0 "$OUTDIR\install.ini" "Setup" "Folder"
    StrCmp $0 "" invalid
    StrCpy $INSTDIR $0
    ReadINIStr $DesktopLink "$OUTDIR\install.ini" "Setup" "Desktop"
    Return
  invalid:
    StrCpy $1 "failed"
    Call FinishWizard
    SetErrorLevel 1
    Quit
  failed:
    System::Free $1
  error:
    MessageBox MB_OK|MB_ICONSTOP "$(SetupError)" /SD IDOK
    SetErrorLevel 1
    Quit
  cancelled:
    SetErrorLevel 2
    Quit
FunctionEnd

Function FinishWizard
  StrCmp $Wizard "" done
  FileOpen $0 "$PLUGINSDIR\wizard\$1" w
  FileClose $0
  System::Call 'kernel32::WaitForSingleObject(p $Wizard, i -1)'
  System::Call 'kernel32::CloseHandle(p $Wizard)'
  StrCpy $Wizard ""
  done:
FunctionEnd

Function CheckDestination
  StrCmp $INSTDIR "" invalid
  StrCmp $ExistingDir "" fresh
  StrCmp $ExistingDir $INSTDIR done invalid
  fresh:
    ${GetRoot} "$INSTDIR" $0
    StrCmp $0 "" invalid
    StrCmp "$0\" "$INSTDIR" invalid
    StrCmp "$0" "$INSTDIR" invalid
    FindFirst $0 $1 "$INSTDIR\*"
    nextEntry:
      StrCmp $1 "" empty
      StrCmp $1 "." skip
      StrCmp $1 ".." skip
      FindClose $0
      Goto invalid
    skip:
      FindNext $0 $1
      Goto nextEntry
    empty:
      FindClose $0
      Goto done
  invalid:
    SetErrorLevel 1
    Abort
  done:
FunctionEnd

!macro checkApp
  SetShellVarContext current
  SetRegView 64
  FindWindow $0 "Transcriber.Desktop.1"
  ${If} $0 != 0
    MessageBox MB_OK|MB_ICONEXCLAMATION "$(CloseApp)" /SD IDOK
    SetErrorLevel 1
    Abort
  ${EndIf}
!macroend

Function .onInit
  ${IfNot} ${RunningX64}
  ${OrIfNot} ${AtLeastWin11}
    MessageBox MB_OK|MB_ICONSTOP "$(WrongSystem)" /SD IDOK
    SetErrorLevel 1
    Abort
  ${EndIf}
  ${GetParameters} $0
  StrCpy $DesktopLink 0
  StrCpy $UpdateMode 0
  ${If} $0 == "/UPDATE"
    StrCpy $UpdateMode 1
    SetAutoClose true
    StrCpy $1 150
    waitForExit:
      FindWindow $0 "Transcriber.Desktop.1"
      StrCmp $0 0 appClosed
      Sleep 200
      IntOp $1 $1 - 1
      IntCmp $1 0 appClosed appClosed waitForExit
    appClosed:
  ${EndIf}
  !insertmacro checkApp
  ReadRegStr $ExistingDir HKCU "${uninstallKey}" "InstallLocation"
  ${If} $ExistingDir != ""
    StrCpy $INSTDIR $ExistingDir
    IfFileExists "${executable}" +2
    Abort
    IfFileExists "$INSTDIR\Uninstall.exe" +2
    Abort
  ${ElseIf} $UpdateMode == 1
    Abort
  ${EndIf}
  ${IfNot} ${Silent}
  ${AndIf} $UpdateMode == 0
    Call StartWizard
  ${EndIf}
  SetSilent silent
FunctionEnd

Function .onInstFailed
  StrCpy $1 "failed"
  Call FinishWizard
  SetErrorLevel 1
FunctionEnd

Function .onInstSuccess
  ${If} $UpdateMode == 1
    Exec '"${executable}"'
  ${ElseIf} $Wizard != ""
    StrCpy $1 "installed"
    Call FinishWizard
    IfFileExists "$PLUGINSDIR\wizard\launch" 0 +2
    Exec '"${executable}"'
  ${EndIf}
FunctionEnd

Function un.onInit
  !insertmacro checkApp
  ReadRegStr $0 HKCU "${uninstallKey}" "InstallLocation"
  ${If} $0 == ""
  ${OrIf} $INSTDIR != $0
  ${OrIfNot} ${FileExists} "$INSTDIR\Uninstall.exe"
    SetErrorLevel 1
    Abort
  ${EndIf}
FunctionEnd

!macro audioExtension extension
  !ifdef removing
    DeleteRegValue HKCU "Software\Classes\${extension}\OpenWithProgids" "Transcriber.Audio"
    DeleteRegKey /ifempty HKCU "Software\Classes\${extension}\OpenWithProgids"
    DeleteRegKey /ifempty HKCU "Software\Classes\${extension}"
  !else
    WriteRegStr HKCU "${appKey}\SupportedTypes" "${extension}" ""
    WriteRegBin HKCU "Software\Classes\${extension}\OpenWithProgids" "Transcriber.Audio" ""
  !endif
!macroend

!macro fileTypes
  !insertmacro audioExtension ".flac"
  !insertmacro audioExtension ".mp3"
  !insertmacro audioExtension ".mp4"
  !insertmacro audioExtension ".mpeg"
  !insertmacro audioExtension ".mpga"
  !insertmacro audioExtension ".m4a"
  !insertmacro audioExtension ".ogg"
  !insertmacro audioExtension ".opus"
  !insertmacro audioExtension ".wav"
  !insertmacro audioExtension ".webm"
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'
!macroend

Section "Transcriber"
  Call CheckDestination
  ClearErrors
  SetOutPath "$INSTDIR"
  IfErrors 0 +2
  Abort
  Call ExtractBundle
  ; Progress is optional. Only .onInstSuccess can confirm installation.
  ${If} $Wizard != ""
    IfErrors 0 +2
    Abort
    FileOpen $0 "$PLUGINSDIR\wizard\copied" w
    IfErrors +2
    FileClose $0
    ClearErrors
  ${EndIf}
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateDirectory "$SMPROGRAMS"
  CreateDirectory "$SENDTO"
  CreateShortcut "$SMPROGRAMS\Transcriber.lnk" "${executable}"
  CreateShortcut "$SENDTO\Transcriber.lnk" "${executable}"
  WriteRegStr HKCU "${uninstallKey}" "DisplayName" "${app}"
  WriteRegStr HKCU "${uninstallKey}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${uninstallKey}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${uninstallKey}" "DisplayIcon" "${executable}"
  WriteRegStr HKCU "${uninstallKey}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${uninstallKey}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${uninstallKey}" "NoModify" 1
  WriteRegDWORD HKCU "${uninstallKey}" "NoRepair" 1
  WriteRegStr HKCU "${appKey}" "FriendlyAppName" "${app}"
  WriteRegStr HKCU "${appKey}\shell\open\command" "" '"${executable}" "%1"'
  WriteRegStr HKCU "${audioKey}" "" "${app}"
  WriteRegStr HKCU "${audioKey}\DefaultIcon" "" '"${executable}",0'
  WriteRegStr HKCU "${audioKey}\shell\open\command" "" '"${executable}" "%1"'
  !insertmacro fileTypes
  IfErrors 0 +2
  Abort
  StrCmp $DesktopLink 1 0 done
  IfFileExists "$DESKTOP\Transcriber.lnk" done
  ClearErrors
  CreateShortcut "$DESKTOP\Transcriber.lnk" "${executable}"
  IfErrors done
  GetFileTime "$DESKTOP\Transcriber.lnk" $0 $1
  IfErrors done
  WriteRegStr HKCU "${uninstallKey}" "DesktopShortcutTime" "$0:$1"
  done:
SectionEnd

Section "Uninstall"
  ; Leave a user-replaced or edited shortcut alone.
  ReadRegStr $2 HKCU "${uninstallKey}" "DesktopShortcutTime"
  GetFileTime "$DESKTOP\Transcriber.lnk" $0 $1
  StrCmp "$0:$1" $2 0 +2
  Delete "$DESKTOP\Transcriber.lnk"
  !define removing
  !insertmacro fileTypes
  DeleteRegKey HKCU "${appKey}"
  DeleteRegKey HKCU "${audioKey}"
  DeleteRegKey HKCU "${uninstallKey}"
  ReadRegStr $0 HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Transcriber"
  StrCmp $0 '"${executable}" --autostart' 0 +2
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Transcriber"
  Delete "$SMPROGRAMS\Transcriber.lnk"
  Delete "$SENDTO\Transcriber.lnk"
  !include "${UNINSTALL_FILES}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
SectionEnd
