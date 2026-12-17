{
This is open-source software licensed under the terms of the MIT License.

Copyright (c) 2026 Petr Červinka - FortSoft <cervinka@fortsoft.eu>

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

unit MainForm;

interface

uses
    Windows, Messages, SysUtils, Classes, Controls, Forms, Menus, StdCtrls, ComCtrls,
    RtfViewer, WindowStateGeometry, AboutForm, HelpForm;

const
    ProductName = 'FSHint';

type
    TMainForm = class(TForm)
        RichTextBox: TRichEdit;
        FormMenu: TPopupMenu;
        FormAboutItem: TMenuItem;
        ViewerMenu: TPopupMenu;
        CopyItem: TMenuItem;
        CopyDivider: TMenuItem;
        SelectAllItem: TMenuItem;
        SelectionDivider: TMenuItem;
        FindItem: TMenuItem;
        FindNextItem: TMenuItem;
        FindPreviousItem: TMenuItem;
        PrintDivider: TMenuItem;
        PrintItem: TMenuItem;
        AboutDivider: TMenuItem;
        AboutItem: TMenuItem;
        procedure FormCreate(Sender: TObject);
        procedure FormResize(Sender: TObject);
        procedure ViewerMenuPopup(Sender: TObject);
        procedure CopyClick(Sender: TObject);
        procedure SelectAllClick(Sender: TObject);
        procedure FindClick(Sender: TObject);
        procedure FindNextClick(Sender: TObject);
        procedure FindPreviousClick(Sender: TObject);
        procedure PrintClick(Sender: TObject);
        procedure AboutClick(Sender: TObject);
        procedure ViewerKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    private
        FSizeGrip: TSizeGrip;
        FAboutForm: TAboutForm;
        FHelpForm: THelpForm;
        FPrinting: Boolean;
        procedure FitStartupDocument;
        procedure FindNext(Reverse: Boolean);
        procedure ShowError(Error: Exception);
        procedure ShowHelp(Sender: TObject);
        procedure WMWindowPosChanging(var Message: TWMWindowPosChanging); message WM_WINDOWPOSCHANGING;
        procedure WMSysCommand(var Message: TMessage); message WM_SYSCOMMAND;
    protected
        procedure DoShow; override;
        procedure Activate; override;
    public
        destructor Destroy; override;
        function AttachInstance: Boolean;
        function LoadStartupDocument: Boolean;
    end;

var
    MainWindow: TMainForm;

implementation

uses
    Math, FindForm, ModernPrintDialog, PersistWindowState;

const
    DocumentName = ProductName + '.rtf';
    DefaultWindowSize = 300;

{$R *.dfm}

// Copies the viewer selection in the clipboard format supported by Windows.
procedure CopyText(Window: HWND; const Text: WideString);
var
    Data: HGLOBAL;
    Source: Pointer;
    Target: Pointer;
    AnsiText: AnsiString;
    Format: UINT;
    ByteCount: Integer;
begin
    if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        AnsiText := AnsiString(Text);
        Source := PChar(AnsiText);
        ByteCount := Length(AnsiText) + 1;
        Format := CF_TEXT;
    end
    else
    begin
        Source := PWideChar(Text);
        ByteCount := (Length(Text) + 1) * SizeOf(WideChar);
        Format := CF_UNICODETEXT;
    end;
    Data := GlobalAlloc(GMEM_MOVEABLE, ByteCount);
    if Data = 0 then
    begin
        RaiseLastOSError;
    end;
    try
        Target := GlobalLock(Data);
        if Target = nil then
        begin
            RaiseLastOSError;
        end;
        Move(Source^, Target^, ByteCount);
        GlobalUnlock(Data);
        if not OpenClipboard(Window) then
        begin
            RaiseLastOSError;
        end;
        try
            if not EmptyClipboard or (SetClipboardData(Format, Data) = 0) then
            begin
                RaiseLastOSError;
            end;
            Data := 0;
        finally
            CloseClipboard;
        end;
    finally
        if Data <> 0 then
        begin
            GlobalFree(Data);
        end;
    end;
end;

// Sets up the default square window and focuses the viewer.
procedure TMainForm.FormCreate(Sender: TObject);
begin
    Application.Title := ProductName;
    HandleNeeded;
    SetBounds(Left, Top, DefaultWindowSize, DefaultWindowSize);
    ActiveControl := RichTextBox;
    FindHelpRequested := ShowHelp;
end;

// Cancels an active print request before the viewer is destroyed.
destructor TMainForm.Destroy;
begin
    FindHelpRequested := nil;
    if HandleAllocated then
    begin
        CancelInformationPrint(Handle);
    end;
    inherited Destroy;
end;

// Reads the executable's full path using the file API available on the running Windows version.
function ExecutablePath: WideString;
var
    Capacity: Integer;
    Count: DWORD;
    AnsiPath: AnsiString;
begin
    if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        SetLength(AnsiPath, MAX_PATH);
        Count := GetModuleFileNameA(0, PChar(AnsiPath), Length(AnsiPath));
        if Count = 0 then
        begin
            RaiseLastOSError;
        end;
        SetLength(AnsiPath, Count);
        Result := WideString(AnsiPath);
        Exit;
    end;
    Capacity := MAX_PATH;
    repeat
        SetLength(Result, Capacity);
        Count := GetModuleFileNameW(0, PWideChar(Result), Capacity);
        if Count = 0 then
        begin
            RaiseLastOSError;
        end;
        Capacity := Capacity * 2;
    until Count < DWORD(Length(Result));
    SetLength(Result, Count);
end;

// Computes a short registration identity from the case-insensitive executable path.
function ExecutableIdentity: string;
var
    Path: WideString;
    First: DWORD;
    Second: DWORD;
    Index: Integer;
    Value: Word;
begin
    Path := ExecutablePath;
    if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        Path := WideString(AnsiLowerCase(AnsiString(Path)));
    end
    else
    begin
        Path := WideLowerCase(Path);
    end;

    First := 2166136261;
    Second := 5381;
    for Index := 1 to Length(Path) do
    begin
        Value := Ord(Path[Index]);
        First := DWORD(Int64(First xor Value) * 16777619 and $FFFFFFFF);
        Second := DWORD(Int64(Second xor Value) * 65599 and $FFFFFFFF);
    end;
    Result := Format('%.8X%.8X', [First, Second]);
end;

// Registers this executable path and activates the existing viewer for the same path.
function TMainForm.AttachInstance: Boolean;
var
    Identity: string;
    Placement: TPersistWindowState;
    Failure: DWORD;
begin
    Result := False;
    try
        Identity := ExecutableIdentity;
    except
        on E: Exception do
        begin
            ShowError(E);
            ExitCode := 1;
            Exit;
        end;
    end;

    Placement := TPersistWindowState.Create(Self);
    Placement.SingleInstance := True;
    Placement.SavingOptions := pwsNone;
    Placement.RegistryPath := '';
    Placement.UseWindowsDefaultLocation := False;
    Placement.UseWindowsDefaultSize := False;
    Placement.PlaceOnScreenAfterLoad := False;
    Result := Placement.Attach(Self, Identity);
    if Result then
    begin
        Exit;
    end;
    Failure := Placement.ErrorCode;
    Placement.Free;
    if Failure <> ERROR_SUCCESS then
    begin
        Application.MessageBox(PChar(SysErrorMessage(Failure)), PChar(Application.Title),
            MB_OK or MB_ICONERROR);
        ExitCode := 1;
    end;
end;

// Builds the path of the companion RTF beside the executable.
function DocumentPath: WideString;
var
    Index: Integer;
begin
    Result := ExecutablePath;
    Index := Length(Result);
    while (Index > 0) and (Result[Index] <> '\') do
    begin
        Dec(Index);
    end;
    SetLength(Result, Index);
    Result := Result + DocumentName;
end;

// Checks whether the companion path refers to a file.
function DocumentExists(const Path: WideString): Boolean;
var
    Attributes: DWORD;
begin
    if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        Attributes := GetFileAttributesA(PChar(AnsiString(Path)));
    end
    else
    begin
        Attributes := GetFileAttributesW(PWideChar(Path));
    end;
    Result := (Attributes <> DWORD(-1)) and (Attributes and FILE_ATTRIBUTE_DIRECTORY = 0);
end;

// Loads the companion RTF and reports a missing file or read failure.
function TMainForm.LoadStartupDocument: Boolean;
var
    Path: WideString;
begin
    Result := False;
    try
        Path := DocumentPath;
        if not DocumentExists(Path) then
        begin
            Application.MessageBox('Cannot open "' + DocumentName + '". File was not found.',
                'Information', MB_OK or MB_ICONINFORMATION);
            Exit;
        end;
        RichTextBox.LoadDocument(Path);
        FitStartupDocument;
        Result := True;
    except
        on E: Exception do
        begin
            ShowError(E);
        end;
    end;
end;

// Fits the document at startup without letting the window leave its monitor's work area.
procedure TMainForm.FitStartupDocument;
var
    Area: TMonitorWorkArea;
    Work: TRect;
    Content: TSize;
    ExtraWidth: Integer;
    ExtraHeight: Integer;
    NewWidth: Integer;
    NewHeight: Integer;
    X: Integer;
    Y: Integer;
begin
    if ReadWindowMonitorWorkArea(Handle, Area) then
    begin
        Work := Area.Work;
    end
    else
    begin
        Work := Screen.WorkAreaRect;
    end;
    ExtraWidth := Width - RichTextBox.Width;
    ExtraHeight := Height - RichTextBox.Height;
    RichTextBox.ToggleWordWrap;
    try
        Content := RichTextBox.ContentSize;
        NewWidth := Min(Max(Width, Content.cx + ExtraWidth), Work.Right - Work.Left);
        NewHeight := Min(Max(Height, Content.cy + ExtraHeight), Work.Bottom - Work.Top);
        SetBounds(Left, Top, NewWidth, NewHeight);
        if (Content.cy > 0)
                and (Content.cy + ExtraHeight <= NewHeight)
                and (Content.cx + ExtraWidth <= NewWidth) then
        begin
            ShowScrollBar(RichTextBox.Handle, SB_BOTH, False);
        end;
    finally
        RichTextBox.ToggleWordWrap;
    end;
    if Content.cx + ExtraWidth > NewWidth then
    begin
        Content := RichTextBox.ContentSize;
        NewHeight := Min(Max(Height, Content.cy + ExtraHeight), Work.Bottom - Work.Top);
    end;
    X := Max(Work.Left, Min(Left, Work.Right - NewWidth));
    Y := Max(Work.Top, Min(Top, Work.Bottom - NewHeight));
    SetBounds(X, Y, NewWidth, NewHeight);
end;

// Keeps opposite margins equal and positions the resize grip when the main window changes size.
procedure TMainForm.FormResize(Sender: TObject);
var
    GripWidth: Integer;
    GripHeight: Integer;
begin
    if RichTextBox = nil then
    begin
        Exit;
    end;
    RichTextBox.SetBounds(RichTextBox.Left, RichTextBox.Top,
        Max(0, ClientWidth - 2 * RichTextBox.Left), Max(0, ClientHeight - 2 * RichTextBox.Top));
    if FSizeGrip <> nil then
    begin
        GripWidth := Min(GetSystemMetrics(SM_CXVSCROLL), Max(0, ClientWidth - RichTextBox.BoundsRect.Right));
        GripHeight := Min(GetSystemMetrics(SM_CYHSCROLL),
            Max(0, ClientHeight - RichTextBox.BoundsRect.Bottom));
        FSizeGrip.SetBounds(ClientWidth - GripWidth, ClientHeight - GripHeight, GripWidth, GripHeight);
        FSizeGrip.Visible := not IsZoomed(Handle) and not IsIconic(Handle);
    end;
end;

// Keeps the startup window hidden until the application shows the loaded viewer.
procedure TMainForm.WMWindowPosChanging(var Message: TWMWindowPosChanging);
begin
    inherited;
    if not Showing then
    begin
        Message.WindowPos^.flags := Message.WindowPos^.flags and not SWP_SHOWWINDOW;
    end;
end;

// Keeps the active window focused when Alt invokes menu mode without a mnemonic.
procedure TMainForm.WMSysCommand(var Message: TMessage);
begin
    if (Message.WParam and $FFF0 = SC_KEYMENU) and (Message.LParam = 0) then
    begin
        Message.Result := 0;
        Exit;
    end;
    inherited;
end;

// Updates the size grip when the viewer becomes visible.
procedure TMainForm.DoShow;
begin
    inherited DoShow;
    TSizeGrip.UpdateForNotificationArea(FSizeGrip, Self);
    FormResize(Self);
end;

// Retargets an open Find window to the main RichEdit.
procedure TMainForm.Activate;
var
    Search: TFindForm;
begin
    inherited Activate;
    Search := GetFindForm(False);
    if (Search <> nil) and Search.Visible then
    begin
        Search.SetTarget(RichTextBox);
    end;
end;

// Updates viewer command availability from the document and selection state.
procedure TMainForm.ViewerMenuPopup(Sender: TObject);
var
    TextLength: Integer;
begin
    TextLength := RichTextBox.DocumentLength;
    CopyItem.Enabled := RichTextBox.TrimmedSelection <> '';
    SelectAllItem.Enabled := RichTextBox.SelLength < TextLength;
    PrintItem.Enabled := (TextLength > 0) and not FPrinting;
end;

// Copies the current RichEdit selection to the clipboard.
procedure TMainForm.CopyClick(Sender: TObject);
var
    Selection: WideString;
begin
    try
        Selection := RichTextBox.TrimmedSelection;
        if Selection <> '' then
        begin
            CopyText(Handle, Selection);
        end;
    except
        on E: Exception do
        begin
            ShowError(E);
        end;
    end;
end;

// Selects the entire RTF document.
procedure TMainForm.SelectAllClick(Sender: TObject);
begin
    RichTextBox.SelectAll;
end;

// Opens the shared Find window for the main viewer.
procedure TMainForm.FindClick(Sender: TObject);
begin
    GetFindForm(True).ShowFind(RichTextBox);
end;

// Finds another occurrence of the current query in the loaded document.
procedure TMainForm.FindNext(Reverse: Boolean);
var
    Search: TFindForm;
begin
    Search := GetFindForm(True);
    Search.SetTarget(RichTextBox);
    Search.FindNext(Reverse);
end;

// Runs the next-match command from the viewer menu.
procedure TMainForm.FindNextClick(Sender: TObject);
begin
    FindNext(False);
end;

// Runs the previous-match command from the viewer menu.
procedure TMainForm.FindPreviousClick(Sender: TObject);
begin
    FindNext(True);
end;

// Prints the loaded RTF text and prevents overlapping requests.
procedure TMainForm.PrintClick(Sender: TObject);
begin
    if FPrinting or (RichTextBox.DocumentLength <= 0) then
    begin
        Exit;
    end;
    FPrinting := True;
    try
        try
            PrintInformation(Handle, Caption, string(RichTextBox.DocumentText), '', RichTextBox.Font,
                Screen.PixelsPerInch, True);
        except
            on E: Exception do
            begin
                ShowPrintError(Handle, E.Message);
            end;
        end;
    finally
        FPrinting := False;
    end;
end;

// Creates About with FSHint metadata and opens it modally.
procedure TMainForm.AboutClick(Sender: TObject);
var
    Product: TAboutProduct;
begin
    if FAboutForm = nil then
    begin
        Product.Name := ProductName;
        Product.Description := 'Simple utility to show RTF file content.';
        Product.WebsiteUrl := 'https://fortsoft.eu/fshint/';
        Product.CopyrightNotice := WideString('Copyright ') + WideChar($00A9) + ' Petr ' + WideChar($010C)
            + 'ervinka - FortSoft 2026';
        FAboutForm := TAboutForm.Create(Self, Product, True);
        FAboutForm.FindReturnTarget := RichTextBox;
    end;
    FAboutForm.ShowAbout(Handle);
end;

// Opens the application's embedded help in a separate window.
procedure TMainForm.ShowHelp(Sender: TObject);
begin
    if FHelpForm = nil then
    begin
        FHelpForm := THelpForm.Create(Self);
        FHelpForm.FindReturnTarget := RichTextBox;
    end;
    if FHelpForm.Visible and not IsWindowEnabled(FHelpForm.Handle) then
    begin
        EnableWindow(FHelpForm.Handle, True);
    end;
    FHelpForm.ShowHelp(Handle);
end;

// Dispatches the viewer shortcuts for closing, help, search, and text commands.
procedure TMainForm.ViewerKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
    if Key = VK_ESCAPE then
    begin
        Key := 0;
        Close;
    end
    else if Key = VK_F1 then
    begin
        Key := 0;
        ShowHelp(Sender);
    end
    else if Key = VK_F3 then
    begin
        Key := 0;
        FindNext(ssShift in Shift);
    end
    else if ssCtrl in Shift then
    begin
        case Key of
            Ord('A'):
                SelectAllClick(Sender);
            Ord('C'):
                CopyClick(Sender);
            Ord('F'):
                FindClick(Sender);
            Ord('P'):
                PrintClick(Sender);
            Ord('W'):
                RichTextBox.ToggleWordWrap;
        else
            Exit;
        end;
        Key := 0;
    end;
end;

// Formats the FSHint error caption with punctuation supported by the running Windows version.
function ErrorTitle: WideString;
begin
    if Win32MajorVersion >= 5 then
    begin
        Result := WideString(ProductName + ' ') + WideChar($2013) + ' Error';
    end
    else
    begin
        Result := ProductName + ' - Error';
    end;
end;

// Displays a viewer error through the ANSI or Unicode message box API.
procedure TMainForm.ShowError(Error: Exception);
const
    Flags = MB_OK or MB_ICONERROR;
begin
    if Win32Platform = VER_PLATFORM_WIN32_WINDOWS then
    begin
        MessageBoxA(Handle, PChar(Error.Message), PChar(AnsiString(ErrorTitle)), Flags);
    end
    else
    begin
        MessageBoxW(Handle, PWideChar(WideString(Error.Message)), PWideChar(ErrorTitle), Flags);
    end;
end;

end.
