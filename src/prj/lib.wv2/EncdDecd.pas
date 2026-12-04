// EncdDecd shim for FreePascal/Lazarus build of libwv2.
//
// The upstream wv2.pas uses Indy's EncdDecd.DecodeString for Base64 decoding.
// Indy is not available here; FPC's fcl-base 'base64' unit ships stream
// filters instead of the Indy helper functions, so we implement the two
// helpers on top of them.
unit EncdDecd;

{$MODE Delphi}

interface

function DecodeString(const s: string): string;
function EncodeString(const s: string): string;

implementation

uses
  Classes, base64;

function DecodeString(const s: string): string;
var
  src, dst: TStringStream;
  dec: TBase64DecodingStream;
  buf: array[0..4095] of Byte;
  n: Integer;
begin
  src := TStringStream.Create(s);
  try
    dec := TBase64DecodingStream.Create(src);
    dst := TStringStream.Create('');
    try
      repeat
        n := dec.Read(buf, SizeOf(buf));
        if n > 0 then
          dst.Write(buf, n);
      until n <= 0;
      Result := dst.DataString;
    finally
      dst.Free;
      dec.Free;
    end;
  finally
    src.Free;
  end;
end;

function EncodeString(const s: string): string;
var
  src, dst: TStringStream;
  enc: TBase64EncodingStream;
begin
  src := TStringStream.Create(s);
  try
    dst := TStringStream.Create('');
    enc := TBase64EncodingStream.Create(dst);
    try
      enc.Write(src.DataString[1], Length(src.DataString));
      enc.Flush;
      Result := dst.DataString;
    finally
      enc.Free;
      dst.Free;
    end;
  finally
    src.Free;
  end;
end;

end.
