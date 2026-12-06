object MainWindow: TMainForm
  Left = 230
  Top = 141
  Caption = 'Hint'
  ClientHeight = 261
  ClientWidth = 284
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Microsoft Sans Serif'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = True
  PopupMenu = FormMenu
  Position = poDefaultPosOnly
  OnCreate = FormCreate
  OnKeyDown = ViewerKeyDown
  OnResize = FormResize
  DesignSize = (
    284
    261)
  PixelsPerInch = 96
  TextHeight = 13
  object RichTextBox: TRichEdit
    Left = 12
    Top = 12
    Width = 260
    Height = 237
    Anchors = [akLeft, akTop, akRight, akBottom]
    Color = clBtnFace
    HideSelection = False
    PopupMenu = ViewerMenu
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 0
  end
  object FormMenu: TPopupMenu
    object FormAboutItem: TMenuItem
      Caption = '&About...'
      OnClick = AboutClick
    end
  end
  object ViewerMenu: TPopupMenu
    OnPopup = ViewerMenuPopup
    object CopyItem: TMenuItem
      Caption = '&Copy'
      ShortCut = 16451
      OnClick = CopyClick
    end
    object CopyDivider: TMenuItem
      Caption = '-'
    end
    object SelectAllItem: TMenuItem
      Caption = 'Select &all'
      ShortCut = 16449
      OnClick = SelectAllClick
    end
    object SelectionDivider: TMenuItem
      Caption = '-'
    end
    object FindItem: TMenuItem
      Caption = '&Find...'
      ShortCut = 16454
      OnClick = FindClick
    end
    object FindNextItem: TMenuItem
      Caption = 'Find &next'
      ShortCut = 114
      OnClick = FindNextClick
    end
    object FindPreviousItem: TMenuItem
      Caption = 'Find &previous'
      ShortCut = 8306
      OnClick = FindPreviousClick
    end
    object PrintDivider: TMenuItem
      Caption = '-'
    end
    object PrintItem: TMenuItem
      Caption = '&Print...'
      ShortCut = 16464
      OnClick = PrintClick
    end
    object AboutDivider: TMenuItem
      Caption = '-'
    end
    object AboutItem: TMenuItem
      Caption = '&About...'
      OnClick = AboutClick
    end
  end
end
