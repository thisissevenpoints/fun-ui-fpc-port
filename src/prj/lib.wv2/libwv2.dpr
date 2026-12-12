// libwv2.dpr: builds libwv2.dll, the WebView2 host used by LibUi2.
//
// Local build for the Fun Windows runtime. Built with FreePascal/Lazarus
// (32-bit, i386-win32) because the upstream project targets Delphi 2006.
// FPC-only adaptations:
//   * extra LCL units linked so a form can be created inside a DLL host
//   * Application is initialized before the first form is created
//   * EncdDecd is provided as a shim unit (see EncdDecd.pas)

library libwv2;

uses
  SysUtils, Windows, Forms, Classes, Interfaces, ActiveX,
  {$IFDEF FPC}Controls, wsfactory, wscontrols, wscomctrls, win32wsfactory,{$ENDIF}
  uWVLoader, wv2;

procedure LogEvt(const s: string);
var
  fs: TFileStream;
  buf: RawByteString;
begin
  try
    buf := s + #13#10;
    try
      fs := TFileStream.Create('D:\simpletasksun-env\wv2.log', fmOpenWrite or fmShareDenyNone);
      fs.Seek(0, soEnd);
    except
      fs := TFileStream.Create('D:\simpletasksun-env\wv2.log', fmCreate or fmShareDenyNone);
    end;
    fs.Write(buf[1], Length(buf));
    fs.Free;
  except
  end;
end;

var
  FNotifyWnd: HWND = 0;
  FCallbackCount: Integer = 0;
  FMsg: AnsiString = '';
  FMsgLen: Integer = 0;

// Copy the pending payload into a caller buffer.
function Wv2Take(buf: PChar; maxLen: Integer): Integer; stdcall;
var
  n: Integer;
begin
  Result := 0;
  n := FMsgLen;
  if n > maxLen then n := maxLen;
  if (buf <> nil) and (n > 0) then
    Move(FMsg[1], buf^, n);
  Result := n;
end;

function Wv2CbTramp(hwnd, msg, wParam, lParam: Integer): Integer; stdcall;
begin
  // Do not call into fun directly: fun's @toCallback stub cannot be invoked
  // from this DLL context. Post the event to the fun host window instead.
  Inc(FCallbackCount);
  if msg = 1 then
  begin
    if (FNotifyWnd <> 0) and IsWindow(FNotifyWnd) then
      PostMessage(FNotifyWnd, $765, 1, 0);
  end
  else if ((msg = 2) or (msg = 3)) and (wParam <> 0) and (lParam > 0) then
  begin
    SetLength(FMsg, lParam);
    Move(PByte(wParam)^, FMsg[1], lParam);
    FMsgLen := lParam;
    if (FNotifyWnd <> 0) and IsWindow(FNotifyWnd) then
      PostMessage(FNotifyWnd, $765, msg, 0);
  end;
  Result := 0;
end;

function Init(cb: Integer): Integer; stdcall;
begin
  LogEvt('Init enter');
  // keep the caller's callback for reference, but route events via the window
  Callback := Wv2CbTramp;
  GlobalWebView2Loader := TWVLoader.Create(nil);
  with GlobalWebView2Loader do
  begin
    UserDataFolder := IncludeTrailingPathDelimiter(ExtractFileDir(GetModuleName(HINSTANCE))) + '\CustomCache';
    // Core configuration: disable CORS
    DisableWebSecurity := True;
    // Disable unused security and tracking features
    SmartScreenProtectionEnabled := False;
    AreBrowserExtensionsEnabled := False;
    EnableTrackingPrevention := False;
    // Additional hardening
    AllowFileAccessFromFiles := False;
    AllowInsecureLocalhost := False;
    HyperlinkAuditing := False;
    // Start WebView2
    StartWebView2;
  end;
  Result := 0;
end;

function Free: Integer; stdcall;
begin
  DestroyGlobalWebView2Loader;
  Result := 0;
end;

function Show(pHandle: Integer): Integer; stdcall;
var
  i: Integer;
begin
  LogEvt('Show enter');
  FNotifyWnd := pHandle;
  WebBrowserForm := TWebBrowserForm.Create(nil);
  LogEvt('form created');
  if pHandle = 0 then
    WebBrowserForm.BorderStyle := bsSizeable;
  WebBrowserForm.Show;
  LogEvt('form shown');
  Result := Integer(WebBrowserForm.Handle);
  LogEvt('handle done');

end;

function Navigate(url: PChar): Integer; stdcall;
begin
  if Assigned(WebBrowserForm) then
    WebBrowserForm.Navigate(url);
  Result := 0;
end;

function PostData(dataPtr: PByte; len: Integer): Integer; stdcall;
begin
  Result := 0;
  // WebView2 shared-buffer calls need an STA with a live message loop.
  if (FNotifyWnd <> 0) and IsWindow(FNotifyWnd) then
    PostMessage(FNotifyWnd, $766, 0, 0); // ask fun to pump before we touch COM
  Application.ProcessMessages;
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  if Assigned(WebBrowserForm) then
    Result := WebBrowserForm.PostBinary(dataPtr, len);
  Application.ProcessMessages;
end;

function ExecScript(script: PChar): Integer; stdcall;
begin
  if Assigned(WebBrowserForm) then
    WebBrowserForm.WVBrowser1.ExecuteScript(script);
  Result := 0;
end;

function Close: Integer; stdcall;
begin
  if Assigned(WebBrowserForm) then
  begin
    WebBrowserForm.Close;
    WebBrowserForm := nil;
  end;
  Result := 0;
end;

function Wv2Pump: Integer; stdcall;
begin
  Application.ProcessMessages;
  Result := 0;
end;

function Wv2SetNotify(hwnd: Integer): Integer; stdcall;
begin
  FNotifyWnd := hwnd;
end;

function Wv2NotifyWnd: Integer; stdcall;
begin
  Result := NativeInt(FNotifyWnd);
end;

function Wv2CbCount: Integer; stdcall;
begin
  Result := FCallbackCount;
end;

function Wv2Status: Integer; stdcall;
begin
  Result := 0;
  if (GlobalWebView2Loader <> nil) and GlobalWebView2Loader.Initialized then
    Result := 1;
  if (WebBrowserForm <> nil) and (WebBrowserForm.WVBrowser1 <> nil) then
  begin
    Result := Result or 2;
    if WebBrowserForm.WVBrowser1.Initialized then
      Result := Result or 4;
  end;
end;

exports
  Init, Free, Show, Navigate, PostData, ExecScript, Close, Wv2Status, Wv2Pump, Wv2CbCount, Wv2Take, Wv2NotifyWnd, Wv2SetNotify;

begin
  LogEvt('dll begin');
  // LCL needs the widgetset (registered by the Interfaces unit) and a full
  // Application.Initialize so window classes exist, even inside a DLL host.
  Application.Initialize;
end.
