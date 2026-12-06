{
This is open-source software licensed under the terms of the MIT License.

Copyright (c) 2026 Petr ?ervinka - FortSoft <cervinka@fortsoft.eu>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

Last modified for version 1.0.0.0
}

unit RtfViewer;

interface

uses
    Windows, Messages, Classes, Controls, ComCtrls;

type
    TRichEdit = class(ComCtrls.TRichEdit)
    private
        FWrapDisabled: Boolean;
        FRequestedSize: TSize;
        FWheelRemainder: Integer;
        procedure ApplyWordWrap;
        function ReadText(SelectionOnly: Boolean): WideString;
        procedure WMMouseWheel(var Message: TWMMouseWheel); message WM_MOUSEWHEEL;
    protected
        procedure CreateParams(var Params: TCreateParams); override;
        procedure CreateWnd; override;
        procedure RequestSize(const Rect: TRect); override;
        procedure KeyPress(var Key: Char); override;
    public
        procedure LoadDocument(const FileName: WideString);
        function ContentSize: TSize;
        procedure ToggleWordWrap;
        function IsWordWrapped: Boolean;
        function TrimmedSelection: WideString;
        function DocumentLength(IncludeCrLf: Boolean = False): Integer;
        function DocumentText: WideString;
    end;

implementation

uses
    SysUtils, RichEdit;

const
    UnicodeCodePage = 1200;

var
    RichEditModule: HMODULE;

// Writes streamed RichEdit text to a memory buffer and reports an allocation failure.
function WriteText(Stream: Longint; Buffer: PByte; Count: Longint; var Written: Longint): Longint; stdcall;
begin
    try
        Written := TMemoryStream(Stream).Write(Buffer^, Count);
        Result := ERROR_SUCCESS;
    except
        on E: EOutOfMemory do
        begin
            Written := 0;
            Result := ERROR_NOT_ENOUGH_MEMORY;
        end;
    end;
end;

// Streams the requested text format from the native RichEdit into memory.
function ReadRichEditStream(Window: HWND; Flags: WPARAM): TMemoryStream;
var
    Stream: TEditStream;
begin
    Result := TMemoryStream.Create;
    try
        Stream.dwCookie := Longint(Result);
        Stream.dwError := 0;
        Stream.pfnCallback := WriteText;
        SendMessage(Window, EM_STREAMOUT, Flags, LPARAM(@Stream));
        if Stream.dwError <> ERROR_SUCCESS then
        begin
            raise EReadError.Create(SysErrorMessage(Stream.dwError));
        end;
    except
        Result.Free;
        raise;
    end;
end;

// Reads the full document or selection through the ANSI RichEdit stream.
function ReadRichEditAnsiText(Window: HWND; SelectionOnly: Boolean): AnsiString;
var
    Buffer: TMemoryStream;
    Flags: WPARAM;
begin
    Flags := SF_TEXT;
    if SelectionOnly then
    begin
        Flags := Flags or SFF_SELECTION;
    end;
    Buffer := ReadRichEditStream(Window, Flags);
    try
        SetString(Result, PChar(Buffer.Memory), Buffer.Size);
    finally
        Buffer.Free;
    end;
end;

// Reads the selected RichEdit text through a Unicode stream.
function ReadRichEditUnicodeSelection(Window: HWND): WideString;
var
    Buffer: TMemoryStream;
begin
    Buffer := ReadRichEditStream(Window, SF_TEXT or SF_UNICODE or SFF_SELECTION);
    try
        SetString(Result, PWideChar(Buffer.Memory), Buffer.Size div SizeOf(WideChar));
    finally
        Buffer.Free;
    end;
end;

// Supplies the next bytes of the RTF file to the native stream-in callback.
function ReadRtf(FileHandle: Longint; Buffer: PByte; Count: Longint;
    var ReadCount: Longint): Longint; stdcall;
begin
    Result := ERROR_SUCCESS;
    if not ReadFile(THandle(FileHandle), Buffer^, Count, DWORD(ReadCount), nil) then
    begin
        Result := GetLastError;
    end;
end;

// Recognizes whitespace that can be removed from a selected text boundary.
function IsWhitespace(Character: WideChar): Boolean;
begin
    case Ord(Character) of
        $0009..$000D, $0020, $0085, $00A0, $1680, $2000..$200A, $2028, $2029, $202F, $205F, $3000:
            Result := True;
    else
        Result := False;
    end;
end;

// Removes leading and trailing whitespace from the selected text.
function TrimText(const Text: WideString): WideString;
var
    First: Integer;
    Last: Integer;
begin
    First := 1;
    Last := Length(Text);
    while (First <= Last) and IsWhitespace(Text[First]) do
    begin
        Inc(First);
    end;
    while (Last >= First) and IsWhitespace(Text[Last]) do
    begin
        Dec(Last);
    end;
    Result := Copy(Text, First, Last - First + 1);
end;

// Uses the newer native RichEdit class when it is available and sets scrollbar styles.
procedure TRichEdit.CreateParams(var Params: TCreateParams);
begin
    inherited CreateParams(Params);
    if RichEditModule = 0 then
    begin
        RichEditModule := LoadLibrary('riched20.dll');
    end;
    if RichEditModule <> 0 then
    begin
        CreateSubClass(Params, 'RichEdit20A');
        Params.WindowClass.style := Params.WindowClass.style and not (CS_HREDRAW or CS_VREDRAW);
    end;
    Params.Style := Params.Style and not ES_AUTOHSCROLL or WS_HSCROLL;
end;

// Enables URL detection and applies the wrapping preference after window creation.
procedure TRichEdit.CreateWnd;
begin
    inherited CreateWnd;
    SendMessage(Handle, EM_AUTOURLDETECT, 1, 0);
    ApplyWordWrap;
end;

// Updates native line wrapping and horizontal scrollbar visibility.
procedure TRichEdit.ApplyWordWrap;
begin
    SendMessage(Handle, EM_SETTARGETDEVICE, 0, Ord(FWrapDisabled));
    if not FWrapDisabled then
    begin
        ShowScrollBar(Handle, SB_HORZ, False);
    end;
end;

// Records the dimensions requested by the native RichEdit layout engine.
procedure TRichEdit.RequestSize(const Rect: TRect);
begin
    FRequestedSize.cx := Rect.Right - Rect.Left;
    FRequestedSize.cy := Rect.Bottom - Rect.Top;
    inherited RequestSize(Rect);
end;

// Measures the document and adds the formatting insets and border of the control.
function TRichEdit.ContentSize: TSize;
var
    FormatRect: TRect;
    Frame: TRect;
    Style: Longint;
begin
    FRequestedSize.cx := 0;
    FRequestedSize.cy := 0;
    SendMessage(Handle, EM_REQUESTRESIZE, 0, 0);
    Result := FRequestedSize;
    if Result.cy > 0 then
    begin
        SendMessage(Handle, EM_GETRECT, 0, LPARAM(@FormatRect));
        SetRectEmpty(Frame);
        Style := GetWindowLong(Handle, GWL_STYLE) and not (WS_HSCROLL or WS_VSCROLL);
        AdjustWindowRectEx(Frame, Style, False, GetWindowLong(Handle, GWL_EXSTYLE));
        Inc(Result.cx, ClientWidth - (FormatRect.Right - FormatRect.Left) + Frame.Right - Frame.Left);
        Inc(Result.cy, ClientHeight - (FormatRect.Bottom - FormatRect.Top) + Frame.Bottom - Frame.Top + 1);
    end;
end;

// Changes the viewer's line-wrapping preference.
procedure TRichEdit.ToggleWordWrap;
begin
    FWrapDisabled := not FWrapDisabled;
    ApplyWordWrap;
end;

// Returns the currently selected line-wrapping mode.
function TRichEdit.IsWordWrapped: Boolean;
begin
    Result := not FWrapDisabled;
end;

// Opens the file and streams its RTF data into the native control.
procedure TRichEdit.LoadDocument(const FileName: WideString);
var
    Document: THandle;
    Stream: TEditStream;
begin
    if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        Document := CreateFileA(PChar(AnsiString(FileName)), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING,
            FILE_ATTRIBUTE_NORMAL, 0);
    end
    else
    begin
        Document := CreateFileW(PWideChar(FileName), GENERIC_READ, FILE_SHARE_READ, nil, OPEN_EXISTING,
            FILE_ATTRIBUTE_NORMAL, 0);
    end;
    if Document = INVALID_HANDLE_VALUE then
    begin
        RaiseLastOSError;
    end;
    try
        Stream.dwCookie := Longint(Document);
        Stream.dwError := 0;
        Stream.pfnCallback := ReadRtf;
        SendMessage(Handle, EM_STREAMIN, SF_RTF, LPARAM(@Stream));
        if Stream.dwError <> ERROR_SUCCESS then
        begin
            raise EReadError.Create('File format is not valid.');
        end;
    finally
        CloseHandle(Document);
    end;
end;

// Measures the document text with the requested line-break form.
function TRichEdit.DocumentLength(IncludeCrLf: Boolean): Integer;
var
    TextLength: TGetTextLengthEx;
begin
    TextLength.flags := GTL_NUMCHARS;
    if IncludeCrLf then
    begin
        TextLength.flags := TextLength.flags or GTL_USECRLF;
    end;
    TextLength.codepage := UnicodeCodePage;
    Result := SendMessage(Handle, EM_GETTEXTLENGTHEX, WPARAM(@TextLength), 0);
    if Result <= 0 then
    begin
        Result := Length(ReadRichEditAnsiText(Handle, False));
    end;
end;

// Reads native RichEdit text or the selection in the supported text format.
function TRichEdit.ReadText(SelectionOnly: Boolean): WideString;
var
    TextInfo: TGetTextEx;
    Count: Integer;
begin
    if RichEditModule = 0 then
    begin
        Result := WideString(ReadRichEditAnsiText(Handle, SelectionOnly));
        Exit;
    end;
    if SelectionOnly then
    begin
        Result := ReadRichEditUnicodeSelection(Handle);
        Exit;
    end;
    TextInfo.flags := GT_USECRLF;
    Count := DocumentLength(True);
    if Count <= 0 then
    begin
        Result := '';
        Exit;
    end;
    SetLength(Result, Count);
    TextInfo.cb := (Count + 1) * SizeOf(WideChar);
    TextInfo.codepage := UnicodeCodePage;
    TextInfo.lpDefaultChar := nil;
    TextInfo.lpUsedDefChar := nil;
    Count := SendMessage(Handle, EM_GETTEXTEX, WPARAM(@TextInfo), LPARAM(PWideChar(Result)));
    if Count > 0 then
    begin
        SetLength(Result, Count);
    end
    else
    begin
        Result := WideString(ReadRichEditAnsiText(Handle, False));
    end;
end;

// Returns the selected viewer text with surrounding whitespace removed.
function TRichEdit.TrimmedSelection: WideString;
begin
    Result := TrimText(ReadText(True));
end;

// Returns the entire document as plain text.
function TRichEdit.DocumentText: WideString;
begin
    Result := ReadText(False);
end;

// Scrolls by whole wheel steps using immediate RichEdit commands.
procedure TRichEdit.WMMouseWheel(var Message: TWMMouseWheel);
var
    Lines: UINT;
    Steps: Integer;
    Index: Integer;
    Command: WPARAM;
begin
    if Message.Keys and (MK_CONTROL or MK_SHIFT) <> 0 then
    begin
        inherited;
        Exit;
    end;

    Inc(FWheelRemainder, Message.WheelDelta);
    Steps := FWheelRemainder div WHEEL_DELTA;
    FWheelRemainder := FWheelRemainder mod WHEEL_DELTA;
    Message.Result := 0;
    if Steps = 0 then
    begin
        Exit;
    end;

    if not SystemParametersInfo(SPI_GETWHEELSCROLLLINES, 0, @Lines, 0) then
    begin
        Lines := 3;
    end;
    if Lines = WHEEL_PAGESCROLL then
    begin
        Command := SB_PAGEDOWN;
        if Steps > 0 then
        begin
            Command := SB_PAGEUP;
        end;
        for Index := 1 to Abs(Steps) do
        begin
            SendMessage(Handle, EM_SCROLL, Command, 0);
        end;
    end
    else if Lines > 0 then
    begin
        SendMessage(Handle, EM_LINESCROLL, 0, -Steps * Integer(Lines));
    end;
end;

// Prevents the read-only editor from handling the viewer's shortcut characters twice.
procedure TRichEdit.KeyPress(var Key: Char);
begin
    if Key in [#1, #3, #6, #16, #23, #27] then
    begin
        Key := #0;
    end;
    inherited KeyPress(Key);
end;

initialization

finalization
    if RichEditModule <> 0 then
    begin
        FreeLibrary(RichEditModule);
    end;

end.
