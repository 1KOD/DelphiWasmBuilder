unit Dates;

{ TDate and TDateTime are Date objects in JavaScript, TTime is text such as "14:30:00".
  An empty date (0) is null. }

interface

uses
  WasmBuilder.JavaScript;

type
  TWeekday = (Monday, Tuesday, Wednesday, Thursday, Friday, Saturday, Sunday);
  TWeekdays = set of TWeekday;

  TAppointment = record
    Subject: string;
    Starts: TDateTime;
    Ends: TDateTime;
    /// null without a reminder
    Reminder: TDateTime;
  end;

  TAge = record
    Years: Integer;
    Months: Integer;
    Days: Integer;
    /// 0 on the birthday
    DaysToBirthday: Integer;
  end;

/// <summary>Date and time of the browser</summary>
[JSExport]
function CurrentTime: TDateTime;

/// <summary>Today, without a time</summary>
[JSExport]
function Today: TDate;

/// <summary>Moves a date by days; a negative number goes back</summary>
/// <param name="Day">Empty means today</param>
[JSExport]
function AddDays(Day: TDate = 0; Count: Integer = 7): TDate;

/// <summary>Moves a time of day; it starts again at midnight</summary>
[JSExport]
function AddMinutes(Time: TTime; Minutes: Integer = 30): TTime;

/// <summary>Age on a given day</summary>
/// <param name="OnDay">Empty means today</param>
[JSExport]
function AgeOf(Birth: TDate; OnDay: TDate = 0): TAge;

/// <summary>Joins a day and a time to an appointment</summary>
/// <param name="Day">Empty means today</param>
/// <param name="Remind">One hour before the start</param>
[JSExport]
function CreateAppointment(const Subject: string = 'Meeting'; Day: TDate = 0; Time: TTime = 0.5;
  Minutes: Integer = 45; Remind: Boolean = True): TAppointment;

/// <summary>Days of a month that fall on the given weekdays</summary>
/// <param name="Days">A set is a number with one bit per value: Monday is 1, Tuesday 2,
/// Wednesday 4. 31 means Monday to Friday</param>
[JSExport]
function DaysOfMonth(Year: Integer = 2027; Month: Integer = 1;
  Days: TWeekdays = [Monday..Friday]): TArray<TDate>;

/// <summary>Dates, numbers and money in the language of wasm.locale</summary>
[JSExport]
function LocaleSample: string;

implementation

uses
  System.SysUtils, System.DateUtils;

function CurrentTime: TDateTime;
begin
  Result := Now;
end;

function Today: TDate;
begin
  Result := Date;
end;

function AddDays(Day: TDate; Count: Integer): TDate;
begin
  if Day = 0 then
    Day := Date;
  Result := IncDay(Day, Count);
end;

function AddMinutes(Time: TTime; Minutes: Integer): TTime;
begin
  Result := TimeOf(IncMinute(EncodeDate(2000, 1, 1) + Time, Minutes));
end;

function AgeOf(Birth, OnDay: TDate): TAge;
var
  Months: Integer;
  Birthday: TDate;
begin
  if Birth = 0 then
    raise EArgumentException.Create('Birth is empty');
  if OnDay = 0 then
    OnDay := Date;
  if OnDay < Birth then
    raise EArgumentOutOfRangeException.Create('The day is before the birth');
  Months := (YearOf(OnDay) - YearOf(Birth)) * 12 + MonthOf(OnDay) - MonthOf(Birth);
  if IncMonth(Birth, Months) > OnDay then
    Dec(Months);
  Result.Years := Months div 12;
  Result.Months := Months mod 12;
  Result.Days := DaysBetween(IncMonth(Birth, Months), OnDay);
  Birthday := IncYear(Birth, YearOf(OnDay) - YearOf(Birth));
  if Birthday < OnDay then
    Birthday := IncYear(Birth, YearOf(OnDay) - YearOf(Birth) + 1);
  Result.DaysToBirthday := DaysBetween(OnDay, Birthday);
end;

function CreateAppointment(const Subject: string; Day: TDate; Time: TTime;
  Minutes: Integer; Remind: Boolean): TAppointment;
begin
  if Day = 0 then
    Day := Date;
  Result := Default(TAppointment);
  Result.Subject := Subject;
  Result.Starts := Day + Time;
  Result.Ends := IncMinute(Result.Starts, Minutes);
  if Remind then
    Result.Reminder := IncHour(Result.Starts, -1);
end;

function DaysOfMonth(Year, Month: Integer; Days: TWeekdays): TArray<TDate>;
var
  Day: TDate;
begin
  Result := nil;
  Day := EncodeDate(Year, Month, 1);
  while MonthOf(Day) = Month do
  begin
    if TWeekday(DayOfTheWeek(Day) - 1) in Days then
      Result := Result + [Day];
    Day := IncDay(Day);
  end;
end;

function LocaleSample: string;
begin
  Result := string.Join(sLineBreak, [
    'Short date: ' + DateToStr(Date),
    'Long date: ' + FormatDateTime('dddddd', Date),
    'Time: ' + TimeToStr(Time),
    'Number: ' + FormatFloat('#,##0.00', 1234567.891),
    'Money: ' + CurrToStrF(1234.5, ffCurrency, 2)]);
end;

end.
