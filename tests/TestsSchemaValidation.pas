unit TestsSchemaValidation;

interface

uses
  DUnitX.TestFramework, Horse, Horse.Commons, Horse.SchemaValidation,
  RESTRequest4D, System.SysUtils, System.Classes, System.JSON, System.Generics.Collections,
  Horse.Core.RouterTree, Horse.Core, System.Rtti;

type
  [TestFixture]
  TTestSchemaValidation = class
  private
    const TEST_PORT = 9098;
    procedure ClearGlobalState;
  public
    [SetupFixture]
    procedure SetupFixture;
    [TearDownFixture]
    procedure TearDownFixture;

    [Test]
    procedure TestValidPayload;
    [Test]
    procedure TestRequiredFields;
    [Test]
    procedure TestTypeValidation;
    [Test]
    procedure TestStringConstraints;
    [Test]
    procedure TestNumberConstraints;
    [Test]
    procedure TestRegexPattern;
    [Test]
    procedure TestEmailFormat;
    [Test]
    procedure TestNestedStructures;
    [Test]
    procedure TestArrayValidation;
    [Test]
    procedure TestIntegrationWithHorse;
  end;

implementation

{ TTestSchemaValidation }

procedure TTestSchemaValidation.ClearGlobalState;
var
  LContext: TRttiContext;
  LType: TRttiInstanceType;
  LField: TRttiField;
  LList: TList<THorseCallback>;
begin
  try
    THorse.StopListen;
  except
  end;
  THorse.Routes := nil;
  THorse.Routes := THorseRouterTree.Create;
  THorse.Port := 9000;
  THorse.Host := '0.0.0.0';

  LContext := TRttiContext.Create;
  try
    LType := LContext.GetType(THorseCore) as TRttiInstanceType;
    if Assigned(LType) then
    begin
      LField := LType.GetField('FCallbacks');
      if Assigned(LField) then
      begin
        LList := TList<THorseCallback>(LField.GetValue(nil).AsObject);
        if Assigned(LList) then
          LList.Clear;
      end;
    end;

    LType := LContext.FindType('Horse.THorse') as TRttiInstanceType;
    if Assigned(LType) then
    begin
      LField := LType.GetField('FCallbacks');
      if Assigned(LField) then
      begin
        LList := TList<THorseCallback>(LField.GetValue(nil).AsObject);
        if Assigned(LList) then
          LList.Clear;
      end;
    end;
  finally
    LContext.Free;
  end;
end;

procedure TTestSchemaValidation.SetupFixture;
begin
  ClearGlobalState;

  // Registrar a rota e o middleware de teste uma vez
  THorse.Use('/test', SchemaValidation('{"type": "object", "properties": {"name": {"type": "string", "minLength": 3}}, "required": ["name"]}'));
  THorse.Post('/test',
    procedure(Req: THorseRequest; Res: THorseResponse)
    begin
      Res.Send('OK');
    end);

  // Iniciar o servidor em thread separada
  TThread.CreateAnonymousThread(
    procedure
    begin
      THorse.Listen(TEST_PORT);
    end).Start;

  Sleep(1500); // Aguarda inicialização do socket listener
end;

procedure TTestSchemaValidation.TearDownFixture;
begin
  ClearGlobalState;
  Sleep(500);
end;

procedure TTestSchemaValidation.TestValidPayload;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"name": {"type": "string"}}, "required": ["name"]}'
  ) as TJSONObject;
  LPayload := TJSONObject.ParseJSONValue('{"name": "Rodrigo"}') as TJSONObject;
  LValidator := THorseSchemaValidator.Create;
  try
    Assert.IsTrue(LValidator.Validate(LSchema, LPayload));
    Assert.AreEqual(0, LValidator.Errors.Count);
  finally
    LValidator.Free;
    LSchema.Free;
    LPayload.Free;
  end;
end;

procedure TTestSchemaValidation.TestRequiredFields;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"name": {"type": "string"}, "age": {"type": "integer"}}, "required": ["name", "age"]}'
  ) as TJSONObject;
  LPayload := TJSONObject.ParseJSONValue('{"name": "Rodrigo"}') as TJSONObject;
  LValidator := THorseSchemaValidator.Create;
  try
    Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
    Assert.AreEqual(1, LValidator.Errors.Count);
    Assert.AreEqual('age', LValidator.Errors[0].Field);
    Assert.AreEqual('O campo é obrigatório', LValidator.Errors[0].Message);
  finally
    LValidator.Free;
    LSchema.Free;
    LPayload.Free;
  end;
end;

procedure TTestSchemaValidation.TestTypeValidation;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"age": {"type": "integer"}}}'
  ) as TJSONObject;
  LPayload := TJSONObject.ParseJSONValue('{"age": "dezoito"}') as TJSONObject;
  LValidator := THorseSchemaValidator.Create;
  try
    Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
    Assert.AreEqual(1, LValidator.Errors.Count);
    Assert.AreEqual('age', LValidator.Errors[0].Field);
    Assert.IsTrue(LValidator.Errors[0].Message.Contains('O tipo de dado deve ser integer'));
  finally
    LValidator.Free;
    LSchema.Free;
    LPayload.Free;
  end;
end;

procedure TTestSchemaValidation.TestStringConstraints;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"code": {"type": "string", "minLength": 3, "maxLength": 5}}}'
  ) as TJSONObject;

  LValidator := THorseSchemaValidator.Create;
  try
    // Caso 1: String muito curta
    LPayload := TJSONObject.ParseJSONValue('{"code": "ab"}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.AreEqual('O campo deve conter no mínimo 3 caracteres', LValidator.Errors[0].Message);
    finally
      LPayload.Free;
    end;

    // Caso 2: String muito longa
    LPayload := TJSONObject.ParseJSONValue('{"code": "abcdef"}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.AreEqual('O campo deve conter no máximo 5 caracteres', LValidator.Errors[0].Message);
    finally
      LPayload.Free;
    end;
  finally
    LValidator.Free;
    LSchema.Free;
  end;
end;

procedure TTestSchemaValidation.TestNumberConstraints;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"score": {"type": "number", "minimum": 1.5, "maximum": 9.9}}}'
  ) as TJSONObject;

  LValidator := THorseSchemaValidator.Create;
  try
    // Caso 1: Valor abaixo do mínimo
    LPayload := TJSONObject.ParseJSONValue('{"score": 1.2}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.IsTrue(LValidator.Errors[0].Message.Contains('maior ou igual a 1.5'));
    finally
      LPayload.Free;
    end;

    // Caso 2: Valor acima do máximo
    LPayload := TJSONObject.ParseJSONValue('{"score": 10.0}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.IsTrue(LValidator.Errors[0].Message.Contains('menor ou igual a 9.9'));
    finally
      LPayload.Free;
    end;
  finally
    LValidator.Free;
    LSchema.Free;
  end;
end;

procedure TTestSchemaValidation.TestRegexPattern;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"sku": {"type": "string", "pattern": "^[0-9]{3}-[A-Z]{2}$"}}}'
  ) as TJSONObject;

  LValidator := THorseSchemaValidator.Create;
  try
    // Caso inválido
    LPayload := TJSONObject.ParseJSONValue('{"sku": "abc-12"}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.AreEqual('O valor não corresponde ao padrão esperado', LValidator.Errors[0].Message);
    finally
      LPayload.Free;
    end;

    // Caso válido
    LPayload := TJSONObject.ParseJSONValue('{"sku": "123-AB"}') as TJSONObject;
    try
      Assert.IsTrue(LValidator.Validate(LSchema, LPayload));
    finally
      LPayload.Free;
    end;
  finally
    LValidator.Free;
    LSchema.Free;
  end;
end;

procedure TTestSchemaValidation.TestEmailFormat;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {"email": {"type": "string", "format": "email"}}}'
  ) as TJSONObject;

  LValidator := THorseSchemaValidator.Create;
  try
    // Caso inválido
    LPayload := TJSONObject.ParseJSONValue('{"email": "invalido.com"}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.AreEqual('O formato do e-mail é inválido', LValidator.Errors[0].Message);
    finally
      LPayload.Free;
    end;

    // Caso válido
    LPayload := TJSONObject.ParseJSONValue('{"email": "suporte@regys.com.br"}') as TJSONObject;
    try
      Assert.IsTrue(LValidator.Validate(LSchema, LPayload));
    finally
      LPayload.Free;
    end;
  finally
    LValidator.Free;
    LSchema.Free;
  end;
end;

procedure TTestSchemaValidation.TestNestedStructures;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {' +
    '  "user": {' +
    '    "type": "object",' +
    '    "properties": {' +
    '      "address": {' +
    '        "type": "object",' +
    '        "properties": {"zip": {"type": "string", "minLength": 8}},' +
    '        "required": ["zip"]' +
    '      }' +
    '    },' +
    '    "required": ["address"]' +
    '  }' +
    '}, "required": ["user"]}'
  ) as TJSONObject;

  LValidator := THorseSchemaValidator.Create;
  try
    // Falha no aninhamento profundo
    LPayload := TJSONObject.ParseJSONValue('{"user": {"address": {"zip": "1234"}}}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.AreEqual('user.address.zip', LValidator.Errors[0].Field);
      Assert.AreEqual('O campo deve conter no mínimo 8 caracteres', LValidator.Errors[0].Message);
    finally
      LPayload.Free;
    end;
  finally
    LValidator.Free;
    LSchema.Free;
  end;
end;

procedure TTestSchemaValidation.TestArrayValidation;
var
  LValidator: THorseSchemaValidator;
  LSchema, LPayload: TJSONObject;
begin
  LSchema := TJSONObject.ParseJSONValue(
    '{"type": "object", "properties": {' +
    '  "tags": {' +
    '    "type": "array",' +
    '    "items": {"type": "string", "minLength": 3}' +
    '  }' +
    '}}'
  ) as TJSONObject;

  LValidator := THorseSchemaValidator.Create;
  try
    LPayload := TJSONObject.ParseJSONValue('{"tags": ["delphi", "ok", "fpc"]}') as TJSONObject;
    try
      Assert.IsFalse(LValidator.Validate(LSchema, LPayload));
      Assert.AreEqual(1, LValidator.Errors.Count);
      Assert.AreEqual('tags[1]', LValidator.Errors[0].Field);
      Assert.AreEqual('O campo deve conter no mínimo 3 caracteres', LValidator.Errors[0].Message);
    finally
      LPayload.Free;
    end;
  finally
    LValidator.Free;
    LSchema.Free;
  end;
end;

procedure TTestSchemaValidation.TestIntegrationWithHorse;
var
  LResponse: IResponse;
  LReqBody, LJSONObj, LErrObj: TJSONObject;
  LErrorsArray: TJSONArray;
begin
  // Teste 1: Payload Inválido (name muito curto)
  LReqBody := TJSONObject.ParseJSONValue('{"name": "Ro"}') as TJSONObject;
  try
    LResponse := TRequest.New
      .BaseURL('http://localhost:' + IntToStr(TEST_PORT) + '/test')
      .Accept('application/json')
      .AddBody(LReqBody.ToJSON)
      .Post;

    Assert.AreEqual(Integer(THTTPStatus.BadRequest), LResponse.StatusCode);
    
    LJSONObj := TJSONObject.ParseJSONValue(LResponse.Content) as TJSONObject;
    try
      Assert.AreEqual('Erro de validação de esquema', LJSONObj.GetValue('error').Value);
      LErrorsArray := LJSONObj.GetValue('errors') as TJSONArray;
      Assert.AreEqual(1, LErrorsArray.Count);
      LErrObj := LErrorsArray.Items[0] as TJSONObject;
      Assert.AreEqual('name', LErrObj.GetValue('field').Value);
      Assert.IsTrue(LErrObj.GetValue('message').Value.Contains('mínimo'));
    finally
      LJSONObj.Free;
    end;
  finally
    LReqBody.Free;
  end;

  // Teste 2: Payload Válido
  LReqBody := TJSONObject.ParseJSONValue('{"name": "Rodrigo"}') as TJSONObject;
  try
    LResponse := TRequest.New
      .BaseURL('http://localhost:' + IntToStr(TEST_PORT) + '/test')
      .Accept('application/json')
      .AddBody(LReqBody.ToJSON)
      .Post;

    Assert.AreEqual(Integer(THTTPStatus.OK), LResponse.StatusCode);
    Assert.AreEqual('OK', LResponse.Content);
  finally
    LReqBody.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestSchemaValidation);

end.
