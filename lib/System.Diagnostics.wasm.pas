{ TStopwatch: tarayıcının performance.now() saatiyle, 100 nanosaniyelik adımlarla }

class procedure TStopwatch.InitStopwatchType;
begin
  FIsHighResolution := True;
  FFrequency := TTimeSpan.TicksPerSecond;
  TickFrequency := 1;
end;

class function TStopwatch.GetTimeStamp: Int64;
begin
  Result := Trunc(_Tick * TTimeSpan.TicksPerMillisecond);
end;
