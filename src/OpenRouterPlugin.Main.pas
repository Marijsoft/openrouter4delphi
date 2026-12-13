unit OpenRouterPlugin.Main;

{ Entry point of the OpenRouter AI plugin.

  The IDE loads this design time package and calls Register, which registers
  the plugin instance in the AI engine (ToolsAPI.AI.AIEngineService). From
  that moment the plugin shows up next to the OpenAI / Claude / Google /
  Ollama plugins shipped with RAD Studio.

  Features exposed:
    - Chat        -> POST /api/v1/chat/completions
    - Instruction -> POST /api/v1/chat/completions (system + user message)
    - ListModels  -> GET  /api/v1/models
    - GenerateImage -> POST /api/v1/chat/completions with modalities ["image","text"] }

interface

uses
  ToolsAPI, ToolsAPI.AI,
  System.Win.Registry, Winapi.Windows, System.SysUtils, System.Classes,
  System.IOUtils, Vcl.ExtCtrls,
  OpenRouterPlugin.Controller, OpenRouterPlugin.Consts, OpenRouterPlugin.Setting;

type
  TOpenRouterPlugin = class(TOpenRouterAIRestClient, IOTAAIPlugin)
  private
    procedure LoadSetting;
    { IOTAAIPlugin }
    function GetName: string;
    function GetFeatures: TAIFeatures;
    function GetEnabled: Boolean;
  public
    { IOTAAIPlugin }
    function Chat(const AQuestion: string): TGUID;
    function LoadModels: TGUID;
    function Instruction(const AInput: string; const AInstruction: string): TGUID;
    function Moderation(const AInput: string): TGUID;
    function GenerateImage(const APrompt: string; const ASize: string; const AFormat: string): TGUID;
    function GenerateSpeechFromText(const AText: string; const AVoice: string): TGUID;
    function GenerateTextFromAudioFile(const AAudioFilePath: string): TGUID;
    function GetSettingFrame(AOwner: TComponent): IOTAAIPluginSetting;
    procedure Cancel;

    property AvailableFeatures: TAIFeatures read GetFeatures;
    property Enabled: Boolean read GetEnabled;
    property Name: string read GetName;
  end;

var
  PluginIndex: Integer = -1;
  OpenRouterPlugin: TOpenRouterPlugin = nil;
  RegisteredService: IOTAAIEngineService = nil;
  RegisterTimer: TTimer = nil;
  RegisterAttempts: Integer = 0;

procedure Register;

implementation

const
  cRegisterMaxAttempts = 40;   { x 250 ms = ~10 secondi }

type
  { Only needed to get an "of object" method for TTimer.OnTimer. }
  TOpenRouterBootstrap = class
  public
    procedure TimerTick(Sender: TObject);
  end;

var
  Bootstrap: TOpenRouterBootstrap = nil;

{ Diagnostics: a few lines appended to OpenRouterAIPlugin.log, next to the .bpl.
  A design time package that fails to register is otherwise completely silent,
  so this is the only way to tell "loaded but not registered" from "not loaded". }
procedure LogMsg(const AText: string);
var
  LPath: string;
begin
  try
    LPath := TPath.Combine(TPath.GetDirectoryName(GetModuleName(HInstance)),
      'OpenRouterAIPlugin.log');
    TFile.AppendAllText(LPath,
      Format('%s  [pid %d]  %s'#13#10,
        [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), GetCurrentProcessId, AText]));
  except
    { never let diagnostics break the IDE }
    try
      TFile.AppendAllText(TPath.Combine(TPath.GetTempPath, 'OpenRouterAIPlugin.log'),
        Format('%s  [pid %d]  %s'#13#10,
          [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), GetCurrentProcessId, AText]));
    except
    end;
  end;
end;

procedure RegisterPluginNow;
begin
  if OpenRouterPlugin <> nil then
    Exit;

  OpenRouterPlugin := TOpenRouterPlugin.Create;
  RegisteredService := AIEngineService;
  PluginIndex := RegisteredService.RegisterPlugin(OpenRouterPlugin);
  LogMsg(Format('Plugin "%s" registered at index %d (plugins now: %d).',
    [OpenRouterPlugin.Name, PluginIndex, RegisteredService.PluginCount]));
end;

{ Returns True when the plugin is registered. Safe to call more than once.
  Note: this must not depend on the package's Register procedure. In RAD Studio
  13 a design time package listed in "Known IDE Packages" is mapped at startup,
  but the IDE may never call the units' Register procedures for it, while the
  initialization section of the unit always runs. Registering from both places
  makes the plugin show up in Smart CodeInsight in every case. }
function TryRegisterPlugin: Boolean;
begin
  Result := OpenRouterPlugin <> nil;
  if Result then
    Exit;

  if AIEngineService <> nil then
    RegisterPluginNow
  else
  begin
    { Fallback: some builds expose the engine through BorlandIDEServices. }
    if Supports(BorlandIDEServices, IOTAAIEngineService, RegisteredService) then
    begin
      OpenRouterPlugin := TOpenRouterPlugin.Create;
      PluginIndex := RegisteredService.RegisterPlugin(OpenRouterPlugin);
      LogMsg(Format('Plugin "%s" registered via BorlandIDEServices at index %d.',
        [OpenRouterPlugin.Name, PluginIndex]));
    end;
  end;

  Result := OpenRouterPlugin <> nil;
end;

procedure StartRetryTimer;
begin
  if (RegisterTimer <> nil) or (OpenRouterPlugin <> nil) then
    Exit;

  LogMsg('AI engine not available yet: retrying with a timer.');
  try
    Bootstrap := TOpenRouterBootstrap.Create;
    RegisterTimer := TTimer.Create(nil);
    RegisterTimer.Interval := 250;
    RegisterTimer.OnTimer := Bootstrap.TimerTick;
  except
    on E: Exception do
    begin
      FreeAndNil(RegisterTimer);
      LogMsg('Timer creation failed: ' + E.ClassName + ': ' + E.Message);
    end;
  end;
end;

{ Deferred registration. If this package happens to be loaded before
  AIEngine370.bpl, AIEngineService is still nil; a short timer retries until
  the engine is there, instead of silently doing nothing. }
procedure TOpenRouterBootstrap.TimerTick(Sender: TObject);
begin
  Inc(RegisterAttempts);

  if TryRegisterPlugin then
  begin
    FreeAndNil(RegisterTimer);
    Exit;
  end;

  if RegisterAttempts >= cRegisterMaxAttempts then
  begin
    FreeAndNil(RegisterTimer);
    LogMsg('AI engine service never became available: plugin NOT registered.');
  end;
end;

procedure Register;
begin
  LogMsg('Register procedure called.');
  if not TryRegisterPlugin then
    StartRetryTimer;
end;

{ TOpenRouterPlugin }

procedure TOpenRouterPlugin.Cancel;
begin
  DoCancel;
end;

function TOpenRouterPlugin.Chat(const AQuestion: string): TGUID;
begin
  LoadSetting;
  Result := TGUID.NewGuid;
  DoChat(AQuestion, Result);
end;

function TOpenRouterPlugin.Instruction(const AInput, AInstruction: string): TGUID;
begin
  LoadSetting;
  Result := TGUID.NewGuid;
  DoInstruction(AInput, AInstruction, Result);
end;

function TOpenRouterPlugin.LoadModels: TGUID;
begin
  LoadSetting;
  Result := TGUID.NewGuid;
  DoLoadModels(Result);
end;

function TOpenRouterPlugin.GenerateImage(const APrompt, ASize, AFormat: string): TGUID;
begin
  LoadSetting;
  Result := TGUID.NewGuid;
  { ASize and AFormat are not used: an OpenRouter image model decides the output
    format, and the requested size is not part of the chat completions API. }
  DoGenerateImage(APrompt, Result);
end;

function TOpenRouterPlugin.Moderation(const AInput: string): TGUID;
begin
  { Not declared in AvailableFeatures }
  Result := TGUID.Empty;
end;

function TOpenRouterPlugin.GenerateSpeechFromText(const AText, AVoice: string): TGUID;
begin
  { Not declared in AvailableFeatures }
  Result := TGUID.Empty;
end;

function TOpenRouterPlugin.GenerateTextFromAudioFile(const AAudioFilePath: string): TGUID;
begin
  { Not declared in AvailableFeatures }
  Result := TGUID.Empty;
end;

function TOpenRouterPlugin.GetEnabled: Boolean;
var
  LReg: TRegistry;
begin
  Result := False;
  LReg := TRegistry.Create;
  try
    LReg.RootKey := HKEY_CURRENT_USER;
    if LReg.OpenKey(TFrame_OpenRouterSetting.GetRegKey, False) then
    begin
      if LReg.ValueExists(cOpenRouterAI_RegKey_Enabled) then
        Result := LReg.ReadBool(cOpenRouterAI_RegKey_Enabled);
      LReg.CloseKey;
    end;
  finally
    LReg.Free;
  end;
end;

function TOpenRouterPlugin.GetFeatures: TAIFeatures;
begin
  Result := [afChat, afInstruction, afListModels, afImageGeneration];
end;

function TOpenRouterPlugin.GetName: string;
begin
  Result := cOpenRouterAI_name;
end;

function TOpenRouterPlugin.GetSettingFrame(AOwner: TComponent): IOTAAIPluginSetting;
begin
  LogMsg('GetSettingFrame called: the IDE is building the plugin options page.');
  Result := TFrame_OpenRouterSetting.Create(AOwner);
end;

procedure TOpenRouterPlugin.LoadSetting;
var
  LReg: TRegistry;
  LTemp: Double;
  LTempText: string;
begin
  { Defaults - the same values used by the setting frame on a first run }
  FBaseURL := cOpenRouterAI_def_BaseUrl;
  FModel := cOpenRouterAI_def_Model;
  FApiKey := EmptyStr;
  FSystemPrompt := cOpenRouterAI_def_SystemPrompt;
  { Not exposed in the options page: they are only informational headers. }
  FSiteURL := cOpenRouterAI_def_SiteURL;
  FAppTitle := cOpenRouterAI_def_AppTitle;
  FTimeOut := cOpenRouterAI_Def_Timeout;
  FTemperature := cOpenRouterAI_def_Temperature;
  FMaxTokens := cOpenRouterAI_def_MaxTokens;
  FWebSearch := False;
  FWebFetch := False;

  LReg := TRegistry.Create;
  try
    LReg.RootKey := HKEY_CURRENT_USER;
    if LReg.OpenKey(TFrame_OpenRouterSetting.GetRegKey, False) then
    begin
      if LReg.ValueExists(cOpenRouterAI_RegKey_BaseURL) then
        FBaseURL := LReg.ReadString(cOpenRouterAI_RegKey_BaseURL).Trim;
      if LReg.ValueExists(cOpenRouterAI_RegKey_Model) then
        FModel := LReg.ReadString(cOpenRouterAI_RegKey_Model).Trim;
      if LReg.ValueExists(cOpenRouterAI_RegKey_ApiKey) then
        FApiKey := LReg.ReadString(cOpenRouterAI_RegKey_ApiKey).Trim;
      if LReg.ValueExists(cOpenRouterAI_RegKey_Timeout) then
        FTimeOut := LReg.ReadInteger(cOpenRouterAI_RegKey_Timeout);

      if LReg.ValueExists(cOpenRouterAI_RegKey_SystemPrompt) then
        FSystemPrompt := LReg.ReadString(cOpenRouterAI_RegKey_SystemPrompt);

      if LReg.ValueExists(cOpenRouterAI_RegKey_Temperature) then
      begin
        LTempText := LReg.ReadString(cOpenRouterAI_RegKey_Temperature).Trim;
        if LTempText.IsEmpty then
          { The field was left empty: do not send the parameter at all. }
          FTemperature := cOpenRouterAI_NoTemperature
        else if TOpenRouterAIRestClient.TryParseFloat(LTempText, LTemp) and
                (LTemp >= 0) and (LTemp <= 2) then
          FTemperature := LTemp
        else
          { Unknown value (e.g. written by an older build): use the default. }
          FTemperature := cOpenRouterAI_def_Temperature;
      end;

      if LReg.ValueExists(cOpenRouterAI_RegKey_MaxTokens) then
        FMaxTokens := StrToIntDef(LReg.ReadString(cOpenRouterAI_RegKey_MaxTokens),
          cOpenRouterAI_def_MaxTokens);

      if LReg.ValueExists(cOpenRouterAI_RegKey_WebSearch) then
        FWebSearch := LReg.ReadBool(cOpenRouterAI_RegKey_WebSearch);
      if LReg.ValueExists(cOpenRouterAI_RegKey_WebFetch) then
        FWebFetch := LReg.ReadBool(cOpenRouterAI_RegKey_WebFetch);

      LReg.CloseKey;
    end;
  finally
    LReg.Free;
  end;

  if FBaseURL.IsEmpty then
    FBaseURL := cOpenRouterAI_def_BaseUrl;
  if FModel.IsEmpty then
    FModel := cOpenRouterAI_def_Model;
  if FTimeOut <= 0 then
    FTimeOut := cOpenRouterAI_Def_Timeout;
  if FMaxTokens < 0 then
    FMaxTokens := cOpenRouterAI_def_MaxTokens;
end;

initialization
  LogMsg('Unit initialization.');
  if not TryRegisterPlugin then
    StartRetryTimer;

finalization
  if RegisterTimer <> nil then
    FreeAndNil(RegisterTimer);

  if Bootstrap <> nil then
    FreeAndNil(Bootstrap);

  if (RegisteredService <> nil) and (PluginIndex <> -1) then
  begin
    RegisteredService.UnregisterPlugin(PluginIndex);
    LogMsg('Plugin unregistered.');
  end;

  RegisteredService := nil;

  { The instance is reference counted: UnregisterPlugin released it }
  OpenRouterPlugin := nil;

end.
