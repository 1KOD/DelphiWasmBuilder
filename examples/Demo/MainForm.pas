unit MainForm;

{ The desktop side: the same units as in the browser, used by a VCL form. }

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.ComCtrls, Vcl.Graphics, Vcl.Dialogs;

type
  TDemoForm = class(TForm)
    Pages: TPageControl;
    CalculatorTab: TTabSheet;
    ExpressionEdit: TEdit;
    CalculateButton: TButton;
    ResultLabel: TLabel;
    HelloButton: TButton;
    TextTab: TTabSheet;
    TextMemo: TMemo;
    AnalyzeButton: TButton;
    TextResult: TMemo;
    OrderTab: TTabSheet;
    LoyalCheck: TCheckBox;
    OrderButton: TButton;
    OrderResult: TMemo;
    SudokuTab: TTabSheet;
    PuzzleMemo: TMemo;
    SolveButton: TButton;
    FilesTab: TTabSheet;
    InspectButton: TButton;
    FractalButton: TButton;
    FileResult: TMemo;
    FractalView: TImage;
    OpenDialog: TOpenDialog;
    procedure FormCreate(Sender: TObject);
    procedure CalculateButtonClick(Sender: TObject);
    procedure HelloButtonClick(Sender: TObject);
    procedure AnalyzeButtonClick(Sender: TObject);
    procedure OrderButtonClick(Sender: TObject);
    procedure SolveButtonClick(Sender: TObject);
    procedure InspectButtonClick(Sender: TObject);
    procedure FractalButtonClick(Sender: TObject);
  end;

var
  DemoForm: TDemoForm;

implementation

{$R *.dfm}

uses
  Calculator, TextTools, Orders, Files, Algorithms, Browser;

procedure TDemoForm.FormCreate(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to 8 do
    PuzzleMemo.Lines.Add(Copy(SAMPLE_SUDOKU, I * 9 + 1, 9));
end;

procedure TDemoForm.CalculateButtonClick(Sender: TObject);
begin
  try
    ResultLabel.Caption := FloatToStr(Evaluate(ExpressionEdit.Text));
  except
    on E: EExpressionError do
      ResultLabel.Caption := E.Message;
  end;
end;

procedure TDemoForm.HelloButtonClick(Sender: TObject);
begin
  SayHello('desktop');
end;

procedure TDemoForm.AnalyzeButtonClick(Sender: TObject);
var
  Report: TTextReport;
  Item: TWordCount;
begin
  Report := AnalyzeText(TextMemo.Text);
  TextResult.Clear;
  TextResult.Lines.Add(Format('%d words, %d sentences, %d letters', [Report.Words, Report.Sentences, Report.Letters]));
  TextResult.Lines.Add('Longest word: ' + Report.LongestWord);
  for Item in TopWords(TextMemo.Text) do
    TextResult.Lines.Add(Format('%s: %d', [Item.Word, Item.Count]));
end;

procedure TDemoForm.OrderButtonClick(Sender: TObject);
var
  Order: TOrder;
  Customer: ICustomer;
begin
  Customer := TCustomer.Create;
  Customer.Name := 'Ada';
  if LoyalCheck.Checked then
    Customer.Points := 150;
  // On the desktop the caller frees the object, as usual
  Order := SampleOrder;
  try
    OrderResult.Text := OrderSummary(CompleteOrder(Order, Customer));
  finally
    Order.Free;
  end;
end;

procedure TDemoForm.SolveButtonClick(Sender: TObject);
begin
  PuzzleMemo.Text := SolveSudoku(PuzzleMemo.Text);
end;

procedure TDemoForm.InspectButtonClick(Sender: TObject);
var
  Content: TStream;
  Report: TFileReport;
begin
  if not OpenDialog.Execute then
    Exit;
  Content := TFile.OpenRead(OpenDialog.FileName);
  try
    Report := InspectFile(Content);
  finally
    Content.Free;
  end;
  FileResult.Clear;
  FileResult.Lines.Add(Format('%d bytes', [Report.Size]));
  FileResult.Lines.Add('CRC-32: ' + Report.Crc32);
  FileResult.Lines.Add('MD5: ' + Report.Md5);
  FileResult.Lines.Add('SHA-256: ' + Report.Sha256);
end;

procedure TDemoForm.FractalButtonClick(Sender: TObject);
var
  Content: TBytesStream;
begin
  Content := TBytesStream.Create(FractalImage(FractalView.Width, FractalView.Height));
  try
    FractalView.Picture.LoadFromStream(Content);
  finally
    Content.Free;
  end;
end;

end.
