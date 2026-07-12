unit Horse.SchemaValidation;

{$IF DEFINED(FPC)}
  {$MODE DELPHI}{$H+}
{$ENDIF}

interface

uses
  {$IF DEFINED(FPC)}
    SysUtils, Classes, Generics.Collections, fpjson, jsonparser, RegExpr,
  {$ELSE}
    System.SysUtils, System.Classes, System.Generics.Collections, System.JSON, System.RegularExpressions,
  {$ENDIF}
  Horse, Horse.Commons;

type
  TValidationError = record
    Field: string;
    Message: string;
  end;

  THorseSchemaValidator = class
  private
    FErrors: TList<TValidationError>;
    class function GetValueType(AValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): string; static;
    class function IsMatchRegex(const AInput, APattern: string): Boolean; static;
    procedure AddError(const AField, AMessage: string);
    procedure ValidateValue(const AField: string; ASchema: TJSONObject; AValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF});
    procedure ValidateObject(const AField: string; ASchema: TJSONObject; AValueObject: TJSONObject);
    procedure ValidateArray(const AField: string; AItemsSchema: TJSONObject; AValueArray: TJSONArray);
    procedure ValidateString(const AField: string; ASchema: TJSONObject; const AValue: string);
    procedure ValidateNumber(const AField: string; ASchema: TJSONObject; AValue: Double);
  public
    constructor Create;
    destructor Destroy; override;
    function Validate(ASchema: TJSONObject; AValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): Boolean;
    function GetErrorsAsJSONArray: TJSONArray;
    property Errors: TList<TValidationError> read FErrors;
  end;

function SchemaValidation(const AJSONSchema: string): THorseCallback; overload;
function SchemaValidation(const AJSONSchema: TJSONObject): THorseCallback; overload;

implementation

{ Funções auxiliares de compatibilidade JSON }

function GetValueByKey(AObj: TJSONObject; const AKey: string): {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
begin
  {$IF DEFINED(FPC)}
  Result := AObj.Find(AKey);
  {$ELSE}
  Result := AObj.GetValue(AKey);
  {$ENDIF}
end;

function GetJSONAsString(AVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): string;
begin
  {$IF DEFINED(FPC)}
  Result := AVal.AsString;
  {$ELSE}
  Result := AVal.Value;
  {$ENDIF}
end;

function GetJSONAsDouble(AVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): Double;
begin
  {$IF DEFINED(FPC)}
  Result := AVal.AsFloat;
  {$ELSE}
  Result := (AVal as TJSONNumber).AsDouble;
  {$ENDIF}
end;

function GetJSONAsInteger(AVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): Int64;
begin
  {$IF DEFINED(FPC)}
  Result := AVal.AsInteger;
  {$ELSE}
  Result := (AVal as TJSONNumber).AsInt64;
  {$ENDIF}
end;

{ THorseSchemaValidator }

constructor THorseSchemaValidator.Create;
begin
  inherited Create;
  FErrors := TList<TValidationError>.Create;
end;

destructor THorseSchemaValidator.Destroy;
begin
  FErrors.Free;
  inherited;
end;

procedure THorseSchemaValidator.AddError(const AField, AMessage: string);
var
  LError: TValidationError;
begin
  LError.Field := AField;
  LError.Message := AMessage;
  FErrors.Add(LError);
end;

class function THorseSchemaValidator.IsMatchRegex(const AInput, APattern: string): Boolean;
var
  {$IF DEFINED(FPC)}
  LReg: TRegExpr;
  {$ENDIF}
  LResult: Boolean;
begin
  LResult := False;
  {$IF DEFINED(FPC)}
  LReg := TRegExpr.Create(APattern);
  try
    LReg.ModifierI := True;
    LResult := LReg.Exec(AInput);
  finally
    LReg.Free;
  end;
  {$ELSE}
  LResult := TRegEx.IsMatch(AInput, APattern, [roIgnoreCase]);
  {$ENDIF}
  Result := LResult;
end;

class function THorseSchemaValidator.GetValueType(AValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): string;
begin
  if not Assigned(AValue) then
    Exit('null');

  {$IF DEFINED(FPC)}
  case AValue.JSONType of
    jtNull: Result := 'null';
    jtBoolean: Result := 'boolean';
    jtNumber:
      begin
        if AValue.InheritsFrom(TJSONFloatNumber) then
        begin
          if Frac(AValue.AsFloat) = 0 then
            Result := 'integer'
          else
            Result := 'number';
        end
        else
          Result := 'integer';
      end;
    jtString: Result := 'string';
    jtObject: Result := 'object';
    jtArray: Result := 'array';
    else Result := 'unknown';
  end;
  {$ELSE}
  if AValue is TJSONNull then
    Result := 'null'
  else if (AValue is TJSONTrue) or (AValue is TJSONFalse) then
    Result := 'boolean'
  else if AValue is TJSONNumber then
  begin
    if Pos('.', AValue.Value) > 0 then
      Result := 'number'
    else
      Result := 'integer';
  end
  else if AValue is TJSONString then
    Result := 'string'
  else if AValue is TJSONObject then
    Result := 'object'
  else if AValue is TJSONArray then
    Result := 'array'
  else
    Result := 'unknown';
  {$ENDIF}
end;

function THorseSchemaValidator.Validate(ASchema: TJSONObject; AValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}): Boolean;
begin
  FErrors.Clear;
  if Assigned(ASchema) and Assigned(AValue) then
    ValidateValue('', ASchema, AValue)
  else
    AddError('', 'Esquema ou valor não fornecido');
  Result := FErrors.Count = 0;
end;

procedure THorseSchemaValidator.ValidateValue(const AField: string; ASchema: TJSONObject; AValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF});
var
  LTypeVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
  LReqType, LActualType: string;
  LItemsVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
begin
  LTypeVal := GetValueByKey(ASchema, 'type');
  LActualType := GetValueType(AValue);

  if Assigned(LTypeVal) then
  begin
    LReqType := GetJSONAsString(LTypeVal);
    if LReqType <> LActualType then
    begin
      // Permitir inteiros passarem na validação de number
      if not ((LReqType = 'number') and (LActualType = 'integer')) then
      begin
        AddError(AField, Format('O tipo de dado deve ser %s (recebido %s)', [LReqType, LActualType]));
        Exit;
      end;
    end;
  end;

  // Validações específicas por tipo
  if LActualType = 'object' then
  begin
    ValidateObject(AField, ASchema, TJSONObject(AValue));
  end
  else if LActualType = 'array' then
  begin
    LItemsVal := GetValueByKey(ASchema, 'items');
    if Assigned(LItemsVal) and (LItemsVal is TJSONObject) then
    begin
      ValidateArray(AField, TJSONObject(LItemsVal), TJSONArray(AValue));
    end;
  end
  else if LActualType = 'string' then
  begin
    ValidateString(AField, ASchema, GetJSONAsString(AValue));
  end
  else if (LActualType = 'number') or (LActualType = 'integer') then
  begin
    ValidateNumber(AField, ASchema, GetJSONAsDouble(AValue));
  end;
end;

procedure THorseSchemaValidator.ValidateObject(const AField: string; ASchema: TJSONObject; AValueObject: TJSONObject);
var
  LRequiredVal, LPropertiesVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
  LRequiredArray: TJSONArray;
  LPropertiesObj: TJSONObject;
  LReqField: string;
  LFieldPath: string;
  LPropVal, LSchemaItem: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
  I: Integer;
  {$IFNDEF FPC}
  LPair: TJSONPair;
  {$ENDIF}
begin
  // Validar Required
  LRequiredVal := GetValueByKey(ASchema, 'required');
  if Assigned(LRequiredVal) and (LRequiredVal is TJSONArray) then
  begin
    LRequiredArray := TJSONArray(LRequiredVal);
    for I := 0 to LRequiredArray.Count - 1 do
    begin
      {$IF DEFINED(FPC)}
      LReqField := LRequiredArray.Items[I].AsString;
      {$ELSE}
      LReqField := LRequiredArray.Items[I].Value;
      {$ENDIF}

      LPropVal := GetValueByKey(AValueObject, LReqField);
      if not Assigned(LPropVal) or (LPropVal is TJSONNull) then
      begin
        if AField.IsEmpty then
          LFieldPath := LReqField
        else
          LFieldPath := AField + '.' + LReqField;
        AddError(LFieldPath, 'O campo é obrigatório');
      end;
    end;
  end;

  // Validar Properties
  LPropertiesVal := GetValueByKey(ASchema, 'properties');
  if Assigned(LPropertiesVal) and (LPropertiesVal is TJSONObject) then
  begin
    LPropertiesObj := TJSONObject(LPropertiesVal);

    {$IF DEFINED(FPC)}
    for I := 0 to LPropertiesObj.Count - 1 do
    begin
      LReqField := LPropertiesObj.Names[I];
      LSchemaItem := LPropertiesObj.Items[I];
      LPropVal := GetValueByKey(AValueObject, LReqField);

      if Assigned(LPropVal) and not (LPropVal is TJSONNull) then
      begin
        if AField.IsEmpty then
          LFieldPath := LReqField
        else
          LFieldPath := AField + '.' + LReqField;

        if LSchemaItem is TJSONObject then
          ValidateValue(LFieldPath, TJSONObject(LSchemaItem), LPropVal);
      end;
    end;
    {$ELSE}
    for LPair in LPropertiesObj do
    begin
      LReqField := LPair.JsonString.Value;
      LSchemaItem := LPair.JsonValue;
      LPropVal := GetValueByKey(AValueObject, LReqField);

      if Assigned(LPropVal) and not (LPropVal is TJSONNull) then
      begin
        if AField.IsEmpty then
          LFieldPath := LReqField
        else
          LFieldPath := AField + '.' + LReqField;

        if LSchemaItem is TJSONObject then
          ValidateValue(LFieldPath, TJSONObject(LSchemaItem), LPropVal);
      end;
    end;
    {$ENDIF}
  end;
end;

procedure THorseSchemaValidator.ValidateArray(const AField: string; AItemsSchema: TJSONObject; AValueArray: TJSONArray);
var
  I: Integer;
  LFieldPath: string;
  LItemVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
begin
  for I := 0 to AValueArray.Count - 1 do
  begin
    LFieldPath := AField + '[' + IntToStr(I) + ']';
    {$IF DEFINED(FPC)}
    LItemVal := AValueArray.Items[I];
    {$ELSE}
    LItemVal := AValueArray.Items[I];
    {$ENDIF}
    ValidateValue(LFieldPath, AItemsSchema, LItemVal);
  end;
end;

procedure THorseSchemaValidator.ValidateString(const AField: string; ASchema: TJSONObject; const AValue: string);
var
  LRuleVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
  LMin, LMax: Int64;
  LPattern: string;
begin
  // minLength
  LRuleVal := GetValueByKey(ASchema, 'minLength');
  if Assigned(LRuleVal) then
  begin
    LMin := GetJSONAsInteger(LRuleVal);
    if Length(AValue) < LMin then
      AddError(AField, Format('O campo deve conter no mínimo %d caracteres', [LMin]));
  end;

  // maxLength
  LRuleVal := GetValueByKey(ASchema, 'maxLength');
  if Assigned(LRuleVal) then
  begin
    LMax := GetJSONAsInteger(LRuleVal);
    if Length(AValue) > LMax then
      AddError(AField, Format('O campo deve conter no máximo %d caracteres', [LMax]));
  end;

  // pattern
  LRuleVal := GetValueByKey(ASchema, 'pattern');
  if Assigned(LRuleVal) then
  begin
    LPattern := GetJSONAsString(LRuleVal);
    if not IsMatchRegex(AValue, LPattern) then
      AddError(AField, 'O valor não corresponde ao padrão esperado');
  end;

  // format
  LRuleVal := GetValueByKey(ASchema, 'format');
  if Assigned(LRuleVal) then
  begin
    if GetJSONAsString(LRuleVal) = 'email' then
    begin
      if not IsMatchRegex(AValue, '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$') then
        AddError(AField, 'O formato do e-mail é inválido');
    end;
  end;
end;

procedure THorseSchemaValidator.ValidateNumber(const AField: string; ASchema: TJSONObject; AValue: Double);
var
  LRuleVal: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
  LMin, LMax: Double;
  LFormatSettings: TFormatSettings;
begin
  {$IF DEFINED(FPC)}
  LFormatSettings := DefaultFormatSettings;
  LFormatSettings.DecimalSeparator := '.';
  {$ELSE}
  LFormatSettings := TFormatSettings.Create('en-US');
  {$ENDIF}

  // minimum
  LRuleVal := GetValueByKey(ASchema, 'minimum');
  if Assigned(LRuleVal) then
  begin
    LMin := GetJSONAsDouble(LRuleVal);
    if AValue < LMin then
      AddError(AField, Format('O valor deve ser maior ou igual a %s', [FloatToStr(LMin, LFormatSettings)]));
  end;

  // maximum
  LRuleVal := GetValueByKey(ASchema, 'maximum');
  if Assigned(LRuleVal) then
  begin
    LMax := GetJSONAsDouble(LRuleVal);
    if AValue > LMax then
      AddError(AField, Format('O valor deve ser menor ou igual a %s', [FloatToStr(LMax, LFormatSettings)]));
  end;
end;

function THorseSchemaValidator.GetErrorsAsJSONArray: TJSONArray;
var
  LErr: TValidationError;
  LErrObj: TJSONObject;
begin
  Result := TJSONArray.Create;
  for LErr in FErrors do
  begin
    LErrObj := TJSONObject.Create;
    {$IF DEFINED(FPC)}
    LErrObj.Add('field', LErr.Field);
    LErrObj.Add('message', LErr.Message);
    Result.Add(LErrObj);
    {$ELSE}
    LErrObj.AddPair('field', LErr.Field);
    LErrObj.AddPair('message', LErr.Message);
    Result.AddElement(LErrObj);
    {$ENDIF}
  end;
end;

{ Middleware }

function SchemaValidation(const AJSONSchema: string): THorseCallback;
var
  LSchema: TJSONObject;
begin
  {$IF DEFINED(FPC)}
  LSchema := GetJSON(AJSONSchema) as TJSONObject;
  {$ELSE}
  LSchema := TJSONObject.ParseJSONValue(AJSONSchema) as TJSONObject;
  {$ENDIF}
  Result := SchemaValidation(LSchema);
end;

function SchemaValidation(const AJSONSchema: TJSONObject): THorseCallback;
begin
  Result :=
    procedure(Req: THorseRequest; Res: THorseResponse; Next: {$IF DEFINED(FPC)}TNextProc{$ELSE}TProc{$ENDIF})
    var
      LValidator: THorseSchemaValidator;
      LJSONValue: {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF};
      LJSONObj: TJSONObject;
      LStrValue: string;
      LHasBodyJSON: Boolean;
      LResponseObj: TJSONObject;
    begin
      LHasBodyJSON := False;
      LJSONObj := nil;

      // 1. Recuperar o body e convertê-lo em JSON
      if (Req.Body<TObject> <> nil) and Req.Body<TObject>.InheritsFrom({$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}) then
      begin
        LJSONValue := {$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}(Req.Body<TObject>);
        if LJSONValue is TJSONObject then
        begin
          LJSONObj := TJSONObject(LJSONValue);
          LHasBodyJSON := True;
        end;
      end
      else
      begin
        LStrValue := Req.Body;
        if not LStrValue.Trim.IsEmpty and LStrValue.StartsWith('{') then
        begin
          try
            {$IF DEFINED(FPC)}
            LJSONObj := GetJSON(LStrValue) as TJSONObject;
            {$ELSE}
            LJSONObj := TJSONObject.ParseJSONValue(LStrValue) as TJSONObject;
            {$ENDIF}
            LHasBodyJSON := Assigned(LJSONObj);
          except
            LHasBodyJSON := False;
          end;
        end;
      end;

      if not LHasBodyJSON then
      begin
        LResponseObj := TJSONObject.Create;
        try
          {$IF DEFINED(FPC)}
          LResponseObj.Add('error', 'O corpo da requisição deve ser um objeto JSON válido');
          Res.Send(LResponseObj.AsJSON);
          {$ELSE}
          LResponseObj.AddPair('error', 'O corpo da requisição deve ser um objeto JSON válido');
          Res.Send(LResponseObj.ToJSON);
          {$ENDIF}
          Res.ContentType('application/json').Status(THTTPStatus.BadRequest);
        finally
          LResponseObj.Free;
        end;
        raise EHorseCallbackInterrupted.Create;
      end
      else
      begin
        // 2. Realizar a validação contra o Schema
        LValidator := THorseSchemaValidator.Create;
        try
          LValidator.Validate(AJSONSchema, LJSONObj);
          if LValidator.Errors.Count > 0 then
          begin
            LResponseObj := TJSONObject.Create;
            try
              {$IF DEFINED(FPC)}
              LResponseObj.Add('error', 'Erro de validação de esquema');
              LResponseObj.Add('errors', LValidator.GetErrorsAsJSONArray);
              Res.Send(LResponseObj.AsJSON);
              {$ELSE}
              LResponseObj.AddPair('error', 'Erro de validação de esquema');
              LResponseObj.AddPair('errors', LValidator.GetErrorsAsJSONArray);
              Res.Send(LResponseObj.ToJSON);
              {$ENDIF}
              Res.ContentType('application/json').Status(THTTPStatus.BadRequest);
            finally
              LResponseObj.Free;
            end;
            raise EHorseCallbackInterrupted.Create;
          end
          else
          begin
            Next();
          end;
        finally
          LValidator.Free;
          // Se fizemos o parse manual do JSON string, precisamos liberar a memória
          if (Req.Body<TObject> = nil) or not Req.Body<TObject>.InheritsFrom({$IF DEFINED(FPC)}TJSONData{$ELSE}TJSONValue{$ENDIF}) then
          begin
            if Assigned(LJSONObj) then
              LJSONObj.Free;
          end;
        end;
      end;
    end;
end;

end.
