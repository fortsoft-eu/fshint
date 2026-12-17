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

unit HelpForm;

interface

uses
    Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls,
    PersistWindowState, WindowStateGeometry, SelectionEdit;

type
    TMemo = class(StdCtrls.TMemo)
    protected
        procedure CreateWnd; override;
        procedure WndProc(var Message: TMessage); override;
    end;

    THelpForm = class(TForm)
        InformationMemo: TMemo;
        CloseButton: TButton;
        procedure FormCreate(Sender: TObject);
        procedure FormResize(Sender: TObject);
        procedure CloseButtonClick(Sender: TObject);
    private
        FSelection: TSelectionEditHandler;
        FFindReturnTarget: TCustomEdit;
        FWindowState: TPersistWindowState;
        FPrinting: Boolean;
        FOwnerWindow: HWND;
        FModalDialog: Boolean;
        FDialogDpi: Integer;
        FSizeGrip: TSizeGrip;
        FLayoutReady: Boolean;
        FLayoutBusy: Boolean;
        FApplicationMode: Boolean;
        procedure ApplyWindowMode;
        procedure UpdateTopmost;
        function ShowForm(OwnerWindow: HWND; ModalDialog: Boolean): Integer;
    protected
        procedure DoShow; override;
        procedure CreateParams(var Params: TCreateParams); override;
        procedure Activate; override;
        procedure DoHide; override;
        procedure KeyDown(var Key: Word; Shift: TShiftState); override;
        procedure WndProc(var Message: TMessage); override;
        procedure WMUpdateUIState(var Message: TMessage); message WM_UPDATEUISTATE;
        function DialogUnits(X, Y: Integer): TSize;
        procedure LayoutControls(NaturalSize: Boolean);
    public
        constructor Create(AOwner: TComponent); override;
        destructor Destroy; override;
        procedure AfterConstruction; override;
        property DialogDpi: Integer read FDialogDpi;
        function ApplyStyle(UpdateFont: Boolean = True): Boolean;
        procedure Refresh;
        procedure ShowFind;
        function FindNext(Reverse: Boolean = False): Boolean;
        procedure PrintReport;
        property FindReturnTarget: TCustomEdit read FFindReturnTarget write FFindReturnTarget;
        function ShowHelp(OwnerWindow: HWND = 0; ApplicationMode: Boolean = True;
            ModalDialog: Boolean = False): Integer;
        property ApplicationMode: Boolean read FApplicationMode;
    end;

implementation

uses
    Math, FindForm, ModernPrintDialog;

{$R *.dfm}

// Applies the owner and dialog frame when Help is created in modal mode.
procedure THelpForm.CreateParams(var Params: TCreateParams);
begin
    inherited CreateParams(Params);
    if FModalDialog then
    begin
        Params.WndParent := FOwnerWindow;
        Params.ExStyle := Params.ExStyle and not WS_EX_APPWINDOW or WS_EX_DLGMODALFRAME;
    end
    else
    begin
        Params.WndParent := 0;
        Params.ExStyle := Params.ExStyle or WS_EX_APPWINDOW;
    end;
end;

// Updates the native owner, extended style, and frame for the current dialog mode.
procedure THelpForm.ApplyWindowMode;
var
    Style: Longint;
begin
    Style := GetWindowLong(Handle, GWL_EXSTYLE);
    if FModalDialog then
    begin
        Style := Style and not WS_EX_APPWINDOW or WS_EX_DLGMODALFRAME;
        SetWindowLong(Handle, GWL_HWNDPARENT, FOwnerWindow);
    end
    else
    begin
        Style := Style and not WS_EX_DLGMODALFRAME or WS_EX_APPWINDOW;
        SetWindowLong(Handle, GWL_HWNDPARENT, 0);
    end;
    SetWindowLong(Handle, GWL_EXSTYLE, Style);
    SetWindowPos(Handle, 0, 0, 0, 0, 0,
        SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE or SWP_FRAMECHANGED);
end;

// Shows or restores Help and returns its modal result when opened as a dialog.
function THelpForm.ShowForm(OwnerWindow: HWND; ModalDialog: Boolean): Integer;
var
    RestoreOwner: Boolean;
begin
    Result := mrNone;
    if Visible then
    begin
        if IsIconic(Handle) then
        begin
            ShowWindow(Handle, SW_RESTORE);
        end;
        BringToFront;
        Exit;
    end;
    FOwnerWindow := OwnerWindow;
    FModalDialog := ModalDialog;
    ApplyWindowMode;
    UpdateTopmost;
    if FModalDialog then
    begin
        RestoreOwner := IsWindow(FOwnerWindow) and IsWindowEnabled(FOwnerWindow);
        if RestoreOwner then
        begin
            EnableWindow(FOwnerWindow, False);
        end;
        try
            Result := ShowModal;
        finally
            if RestoreOwner and IsWindow(FOwnerWindow) then
            begin
                EnableWindow(FOwnerWindow, True);
            end;
            FModalDialog := False;
            ApplyWindowMode;
        end;
    end
    else
    begin
        Show;
        BringToFront;
    end;
end;

// Keeps Help at the same topmost level as its owner.
procedure THelpForm.UpdateTopmost;
var
    Position: HWND;
begin
    Position := HWND_NOTOPMOST;
    if IsWindow(FOwnerWindow) and (GetWindowLong(FOwnerWindow, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0) then
    begin
        Position := HWND_TOPMOST;
    end;
    SetWindowPos(Handle, Position, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;

// Captures the initial dialog DPI before the form resource is loaded.
constructor THelpForm.Create(AOwner: TComponent);
begin
    FDialogDpi := Screen.PixelsPerInch;
    inherited Create(AOwner);
end;

// Enables form shortcuts and attaches window placement to the completed form.
procedure THelpForm.AfterConstruction;
begin
    inherited AfterConstruction;
    KeyPreview := True;
    FWindowState := AttachDialogWindowState(Self, DialogWindowRegistryPath);
end;

// Applies the help edit's left inset and raises its text limit.
procedure TMemo.CreateWnd;
begin
    inherited CreateWnd;
    SendMessage(Handle, EM_SETMARGINS, EC_LEFTMARGIN, 1);
    SendMessage(Handle, EM_SETLIMITTEXT, $7FFFFFFE, 0);
end;

// Maintains the help edit's inset and preserves normal dialog keyboard navigation.
procedure TMemo.WndProc(var Message: TMessage);
begin
    if Message.Msg = EM_SETMARGINS then
    begin
        Message.WParam := Message.WParam or EC_LEFTMARGIN;
        Message.LParam := Message.LParam and $FFFF0000 or 1;
    end;
    inherited WndProc(Message);
    if (Message.Msg = WM_GETDLGCODE)
        and (Message.WParam in [VK_RETURN, VK_ESCAPE, VK_TAB]) then
    begin
        Message.Result := Message.Result and not DLGC_WANTALLKEYS;
    end;
    if Message.Msg = WM_SETFONT then
    begin
        SendMessage(Handle, EM_SETMARGINS, EC_LEFTMARGIN, 1);
    end;
end;

// Makes the help edit the target of an open Find window when Help becomes active.
procedure THelpForm.Activate;
begin
    inherited Activate;
    RetargetVisibleFind(InformationMemo, FModalDialog);
end;

// Cancels printing, saves placement, and releases the help edit as the search target.
procedure THelpForm.DoHide;
begin
    CancelInformationPrint(Handle);
    if FWindowState <> nil then
    begin
        FWindowState.Save;
    end;
    inherited DoHide;
    ReleaseFindTarget(InformationMemo, FFindReturnTarget);
end;

// Refreshes Help after a system metric, theme, display, or DPI change.
procedure THelpForm.WndProc(var Message: TMessage);
begin
    inherited WndProc(Message);
    if UpdateDialogMetrics(WindowHandle, Message, FDialogDpi) then
    begin
        ApplyStyle;
    end;
end;

// Invalidates the form and its child controls after keyboard cues change.
procedure THelpForm.WMUpdateUIState(var Message: TMessage);
begin
    inherited;
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_ALLCHILDREN);
end;

// Applies the current dialog font, icon, and layout.
function THelpForm.ApplyStyle(UpdateFont: Boolean): Boolean;
var
    Metrics: TNonClientMetrics;
    DialogFont: HFONT;
begin
    Result := True;
    if UpdateFont then
    begin
        FillChar(Metrics, SizeOf(Metrics), 0);
        Metrics.cbSize := SizeOf(Metrics);
        Result := SystemParametersInfo(SPI_GETNONCLIENTMETRICS, SizeOf(Metrics), @Metrics, 0);
        if not Result then
        begin
            Exit;
        end;
        Metrics.lfMessageFont.lfHeight := MulDiv(Metrics.lfMessageFont.lfHeight, FDialogDpi,
            Screen.PixelsPerInch);
        DialogFont := CreateFontIndirect(Metrics.lfMessageFont);
        Result := DialogFont <> 0;
        if not Result then
        begin
            Exit;
        end;
        Font.Handle := DialogFont;
    end;
    Icon.Assign(Application.Icon);
    LayoutControls(True);
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_ALLCHILDREN);
end;

// Opens the shared Find window for the help text.
procedure THelpForm.ShowFind;
begin
    GetFindForm(True).ShowFind(InformationMemo);
end;

// Finds another match in Help and applies the requested direction reversal.
function THelpForm.FindNext(Reverse: Boolean): Boolean;
var
    Search: TFindForm;
begin
    Search := GetFindForm(True);
    Search.SetTarget(InformationMemo);
    Result := Search.FindNext(Reverse);
end;

// Prints the help text or its selection and guards against overlapping print requests.
procedure THelpForm.PrintReport;
begin
    if FPrinting then
    begin
        Exit;
    end;
    FPrinting := True;
    try
        try
            PrintInformation(Handle, Caption, InformationMemo.Text, InformationMemo.SelText,
                InformationMemo.Font, DialogDpi, InformationMemo.WordWrap);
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

// Dispatches the Find, Find Next, Print, and Close shortcuts.
procedure THelpForm.KeyDown(var Key: Word; Shift: TShiftState);
begin
    if (Key = Ord('F')) and (ssCtrl in Shift) then
    begin
        Key := 0;
        ShowFind;
    end
    else if Key = VK_F3 then
    begin
        Key := 0;
        FindNext(ssShift in Shift);
    end
    else if (Key = Ord('P')) and (ssCtrl in Shift) then
    begin
        Key := 0;
        PrintReport;
    end
    else if Key = VK_ESCAPE then
    begin
        Key := 0;
        Close;
    end
    else
    begin
        inherited KeyDown(Key, Shift);
    end;
end;

// Loads embedded help, installs edit selection, and sizes the dialog.
procedure THelpForm.FormCreate(Sender: TObject);
var
    Size: TSize;
    Text: TResourceStream;
begin
    FApplicationMode := True;
    Text := TResourceStream.Create(HInstance, 'HELP_TEXT', RT_RCDATA);
    try
        InformationMemo.Lines.LoadFromStream(Text);
    finally
        Text.Free;
    end;
    FSelection := TSelectionEditHandler.Create(Self, InformationMemo);
    ApplyStyle;
    Size := DialogUnits(310, 246);
    ClientWidth := Size.cx;
    ClientHeight := Size.cy;
    FLayoutReady := True;
    Refresh;
    ActiveControl := CloseButton;
end;

// Releases edit selection and saves window placement before the form is destroyed.
destructor THelpForm.Destroy;
begin
    FreeAndNil(FSelection);
    if FWindowState <> nil then
    begin
        FWindowState.Save;
    end;
    FreeAndNil(FWindowState);
    inherited Destroy;
end;

// Converts the dialog's punctuation to ASCII on older Windows versions.
function ReplaceUiPunctuation(const Text: WideString): WideString;
var
    Index: Integer;
begin
    Result := Text;
    if Win32MajorVersion >= 5 then
    begin
        Exit;
    end;
    Result := '';
    for Index := 1 to Length(Text) do
    begin
        case Text[Index] of
            #$2013, #$2014:
                Result := Result + '-';
            #$2026:
                Result := Result + '...';
        else
            Result := Result + Text[Index];
        end;
    end;
end;

// Updates the help caption and reflows the dialog.
procedure THelpForm.Refresh;
begin
    Caption := ReplaceUiPunctuation(WideString(Application.Title + ' ') + WideChar($2014) + ' Help');
    LayoutControls(True);
end;

// Sets the requested application and dialog modes before opening Help.
function THelpForm.ShowHelp(OwnerWindow: HWND; ApplicationMode, ModalDialog: Boolean): Integer;
begin
    FApplicationMode := ApplicationMode;
    Refresh;
    Result := ShowForm(OwnerWindow, ModalDialog);
end;

// Updates the resize grip and positions the controls when Help opens.
procedure THelpForm.DoShow;
begin
    inherited DoShow;
    TSizeGrip.UpdateForNotificationArea(FSizeGrip, Self);
    LayoutControls(False);
end;

// Converts dialog units to pixels using the current form font.
function THelpForm.DialogUnits(X, Y: Integer): TSize;
var
    UnitX: Integer;
    UnitY: Integer;
begin
    Canvas.Font.Assign(Font);
    UnitX := Canvas.TextWidth('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz');
    UnitX := (UnitX div 26 + 1) div 2;
    UnitY := Canvas.TextHeight('Ag');
    Result.cx := MulDiv(X, UnitX, 4);
    Result.cy := MulDiv(Y, UnitY, 8);
end;

// Positions the help text, Close button, and resize grip.
procedure THelpForm.LayoutControls(NaturalSize: Boolean);
var
    Margin: TSize;
    Gap: TSize;
    ButtonY: Integer;
    GripWidth: Integer;
    GripHeight: Integer;
    Flags: UINT;
begin
    if not FLayoutReady or FLayoutBusy or IsIconic(Handle) then
    begin
        Exit;
    end;
    FLayoutBusy := True;
    try
        Margin := DialogUnits(8, 8);
        Gap := DialogUnits(4, 6);
        ButtonY := ClientHeight - Margin.cy - CloseButton.Height;
        CloseButton.SetBounds(ClientWidth - Margin.cx - CloseButton.Width, ButtonY,
            CloseButton.Width, CloseButton.Height);
        InformationMemo.SetBounds(Margin.cx, Margin.cy, Max(1, ClientWidth - 2 * Margin.cx),
            Max(1, ButtonY - Gap.cy - Margin.cy));
        if FSizeGrip <> nil then
        begin
            GripWidth := GetSystemMetrics(SM_CXVSCROLL);
            GripHeight := GetSystemMetrics(SM_CYHSCROLL);
            Flags := SWP_NOACTIVATE or SWP_SHOWWINDOW;
            if IsZoomed(Handle) then
            begin
                Flags := SWP_NOACTIVATE or SWP_HIDEWINDOW;
            end;
            SetWindowPos(FSizeGrip.Handle, HWND_BOTTOM, ClientWidth - GripWidth, ClientHeight - GripHeight,
                GripWidth, GripHeight, Flags);
        end;
    finally
        FLayoutBusy := False;
    end;
end;

// Repositions the controls after the window size changes.
procedure THelpForm.FormResize(Sender: TObject);
begin
    LayoutControls(False);
end;

// Closes Help.
procedure THelpForm.CloseButtonClick(Sender: TObject);
begin
    Close;
end;

end.
