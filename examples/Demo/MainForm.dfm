object DemoForm: TDemoForm
  Left = 0
  Top = 0
  Caption = 'Delphi WebAssembly Demo - desktop'
  ClientHeight = 380
  ClientWidth = 600
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -15
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnCreate = FormCreate
  TextHeight = 20
  object Pages: TPageControl
    Left = 0
    Top = 0
    Width = 600
    Height = 380
    ActivePage = CalculatorTab
    Align = alClient
    TabOrder = 0
    object CalculatorTab: TTabSheet
      Caption = 'Calculator'
      object ResultLabel: TLabel
        Left = 16
        Top = 60
        Width = 8
        Height = 20
        Caption = '-'
      end
      object ExpressionEdit: TEdit
        Left = 16
        Top = 16
        Width = 360
        Height = 28
        TabOrder = 0
        Text = '2 * (3 + 4) ^ 2'
      end
      object CalculateButton: TButton
        Left = 384
        Top = 16
        Width = 96
        Height = 28
        Caption = 'Calculate'
        Default = True
        TabOrder = 1
        OnClick = CalculateButtonClick
      end
      object HelloButton: TButton
        Left = 16
        Top = 100
        Width = 96
        Height = 28
        Caption = 'Say hello'
        TabOrder = 2
        OnClick = HelloButtonClick
      end
    end
    object TextTab: TTabSheet
      Caption = 'Text'
      object TextMemo: TMemo
        Left = 16
        Top = 16
        Width = 560
        Height = 110
        Lines.Strings = (
          'The same Pascal code runs on the desktop and in the browser. The code is compiled twice.')
        ScrollBars = ssVertical
        TabOrder = 0
      end
      object AnalyzeButton: TButton
        Left = 16
        Top = 136
        Width = 96
        Height = 28
        Caption = 'Analyze'
        TabOrder = 1
        OnClick = AnalyzeButtonClick
      end
      object TextResult: TMemo
        Left = 16
        Top = 176
        Width = 560
        Height = 150
        ReadOnly = True
        TabOrder = 2
      end
    end
    object OrderTab: TTabSheet
      Caption = 'Order'
      object LoyalCheck: TCheckBox
        Left = 16
        Top = 20
        Width = 220
        Height = 20
        Caption = 'Customer has 150 points'
        TabOrder = 0
      end
      object OrderButton: TButton
        Left = 244
        Top = 16
        Width = 140
        Height = 28
        Caption = 'Complete order'
        TabOrder = 1
        OnClick = OrderButtonClick
      end
      object OrderResult: TMemo
        Left = 16
        Top = 56
        Width = 560
        Height = 180
        ReadOnly = True
        TabOrder = 2
      end
    end
    object SudokuTab: TTabSheet
      Caption = 'Sudoku'
      object PuzzleMemo: TMemo
        Left = 16
        Top = 16
        Width = 160
        Height = 220
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -19
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        TabOrder = 0
      end
      object SolveButton: TButton
        Left = 192
        Top = 16
        Width = 96
        Height = 28
        Caption = 'Solve'
        TabOrder = 1
        OnClick = SolveButtonClick
      end
    end
    object FilesTab: TTabSheet
      Caption = 'Files'
      object FractalView: TImage
        Left = 16
        Top = 160
        Width = 280
        Height = 175
      end
      object InspectButton: TButton
        Left = 16
        Top = 16
        Width = 140
        Height = 28
        Caption = 'Inspect a file...'
        TabOrder = 0
        OnClick = InspectButtonClick
      end
      object FractalButton: TButton
        Left = 164
        Top = 16
        Width = 140
        Height = 28
        Caption = 'Draw a fractal'
        TabOrder = 1
        OnClick = FractalButtonClick
      end
      object FileResult: TMemo
        Left = 16
        Top = 56
        Width = 560
        Height = 96
        ReadOnly = True
        TabOrder = 2
      end
    end
  end
  object OpenDialog: TOpenDialog
    Left = 520
    Top = 48
  end
end
