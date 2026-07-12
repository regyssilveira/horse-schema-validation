program Sample;

{$APPTYPE CONSOLE}

{$IF DEFINED(FPC)}
  {$MODE DELPHI}{$H+}
{$ENDIF}

uses
  {$IF DEFINED(FPC)}
  SysUtils,
  {$ELSE}
  System.SysUtils,
  {$ENDIF}
  Horse,
  Horse.SchemaValidation;

const
  USER_SCHEMA =
    '{' +
    '  "type": "object",' +
    '  "properties": {' +
    '    "name": {' +
    '      "type": "string",' +
    '      "minLength": 3,' +
    '      "maxLength": 50' +
    '    },' +
    '    "age": {' +
    '      "type": "integer",' +
    '      "minimum": 18' +
    '    },' +
    '    "email": {' +
    '      "type": "string",' +
    '      "format": "email"' +
    '    }' +
    '  },' +
    '  "required": ["name", "email"]' +
    '}';

begin
  // Rota com validação de esquema no payload
  THorse.Post('/users', SchemaValidation(USER_SCHEMA),
    procedure(Req: THorseRequest; Res: THorseResponse)
    begin
      Res.Send('Usuário criado com sucesso!').Status(201);
    end);

  Writeln('Server is running on port 9000');
  THorse.Listen(9000);
end.
