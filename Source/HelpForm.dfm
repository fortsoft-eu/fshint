object HelpForm: THelpForm
    Left = 192
    Top = 107
    BorderIcons = [biSystemMenu, biMinimize, biMaximize]
    BorderStyle = bsSizeable
    Caption = 'Help'
    ClientHeight = 400
    ClientWidth = 465
    Color = clBtnFace
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -11
    Font.Name = 'MS Sans Serif'
    Font.Style = []
    Position = poScreenCenter
    OnCreate = FormCreate
    OnResize = FormResize
    PixelsPerInch = 96
    TextHeight = 13
    object InformationMemo: TMemo
        Left = 12
        Top = 13
        Width = 441
        Height = 341
        Anchors = [akLeft, akTop, akRight, akBottom]
        HideSelection = False
        Color = clBtnFace
        ReadOnly = True
        ScrollBars = ssVertical
        TabOrder = 0
    end
    object CloseButton: TButton
        Left = 378
        Top = 364
        Width = 75
        Height = 23
        Anchors = [akRight, akBottom]
        Cancel = True
        Caption = '&Close'
        Default = True
        TabOrder = 1
        OnClick = CloseButtonClick
    end
end
