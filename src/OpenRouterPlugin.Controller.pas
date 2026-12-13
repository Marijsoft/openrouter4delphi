unit OpenRouterPlugin.Controller;

{ REST plumbing and notifier management for the OpenRouter AI plugin.

  Design notes (differences from the Embarcadero DeepSeek/Cohere demos):

  * Every plugin call builds its own TRESTClient/TRESTRequest/TRESTResponse
    triple (see TOpenRouterCall). Several requests can therefore run at the
    same time - the IDE is allowed to call Chat on more than one plugin
    instance in parallel - and each call releases its objects when done.
    DoCancel cancels all the calls that are still in flight.

  * The request/response JSON is built and parsed with System.JSON instead of
    the RTTI based Rest.Json marshalling used by the demos. OpenRouter answers
    are not strictly typed (for example the error 'code' can be a number or a
    string, and 'content' can be a string or an array of parts), so explicit
    parsing is more robust there.

  * The plugin implements Chat, Instruction, ListModels and image generation.
    Moderation, text to speech and speech to text are not exposed by
    OpenRouter, so they are not declared in AvailableFeatures. }

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.NetEncoding,
  System.Generics.Collections, System.SyncObjs,
  Rest.Client, Rest.Types,
  ToolsAPI, ToolsAPI.AI,
  OpenRouterPlugin.Consts;

type
  /// <summary> Owner of the REST objects used by a single HTTP call. </summary>
  TOpenRouterCall = class
  private
    FClient: TRESTClient;
    FRequest: TRESTRequest;
    FResponse: TRESTResponse;
  public
    constructor Create;
    destructor Destroy; override;
    property Client: TRESTClient read FClient;
    property Request: TRESTRequest read FRequest;
    property Response: TRESTResponse read FResponse;
  end;

  /// <summary>
  /// REST layer of the plugin. It also stores the notifiers added by the
  /// consumers (the IDE, wizards, third party plugins, ...) and forwards the
  /// answers to them.
  /// </summary>
  TOpenRouterAIRestClient = class(TNotifierObject)
  private
    FNotifyList: TList<IOTAAIServicesNotifier>;
    FNotifyLock: TCriticalSection;
    FCalls: TList<TOpenRouterCall>;
    FCallLock: TCriticalSection;
    FShutDown: Boolean;

    procedure AddCall(const ACall: TOpenRouterCall);
    procedure RemoveCall(const ACall: TOpenRouterCall);
    function SnapshotNotifiers: TArray<IOTAAIServicesNotifier>;

    procedure NotifyAnswer(const AMessage: string; const ARequestID: TGUID);
    procedure NotifyError(const AMessage: string; const ARequestID: TGUID);
    procedure NotifyModels(const AModels: TArray<string>; const ARequestID: TGUID);
    procedure NotifyImage(const AImageUrl: string; const ARequestID: TGUID);

    function CheckApiKey(const ARequestID: TGUID): Boolean;
    function CheckStatus(const ACall: TOpenRouterCall; const ARequestID: TGUID): Boolean;
    function ExecuteCall(const ABaseUrl: string; const AHttpMethod: TRESTRequestMethod;
      const ABody: TJSONObject; const ARequestID: TGUID;
      const AOnSuccess: TProc<TOpenRouterCall>): Boolean;
    procedure HandleChatResponse(const ACall: TOpenRouterCall; const ARequestID: TGUID);
    procedure HandleModelsResponse(const ACall: TOpenRouterCall; const ARequestID: TGUID);
    function BuildChatBody(const APrompt, ASystemPrompt: string;
      const AWantImage: Boolean): TJSONObject;
  protected
    { Settings - loaded from the registry by the concrete plugin }
    FBaseURL: string;
    FModel: string;
    FApiKey: string;
    FSystemPrompt: string;
    FSiteURL: string;
    FAppTitle: string;
    FTimeOut: Integer;
    FMaxTokens: Integer;
    FTemperature: Double;
    { OpenRouter server tools, off by default }
    FWebSearch: Boolean;
    FWebFetch: Boolean;

    { IOTAAIPlugin support }
    procedure DoCancel;
    function AddNotifier(const ANotifier: IOTAAIServicesNotifier): Integer;
    procedure RemoveNotifier(const AIndex: Integer);

    { Operations - all of them are asynchronous }
    function DoChat(const APrompt: string; const ARequestID: TGUID): Boolean;
    function DoInstruction(const AInput, AInstruction: string; const ARequestID: TGUID): Boolean;
    function DoGenerateImage(const APrompt: string; const ARequestID: TGUID): Boolean;
    function DoLoadModels(const ARequestID: TGUID): Boolean;

    { Returns the /models URL matching the configured chat completions URL }
    function GetModelsURL: string;
  public
    constructor Create;
    destructor Destroy; override;

    { Helpers that do not need a plugin instance (used by the setting frame) }
    class function GetModelsURLFrom(const ABaseUrl: string): string; static;
    { Restituisce solo la chiave: accetta "sk-or-v1-..." ma anche
      "Bearer sk-or-v1-..." (incollato da un header) e toglie spazi e a capo.
      L'header Authorization aggiunge "Bearer " da solo. }
    class function NormalizeApiKey(const AValue: string): string; static;
    { Accetta sia "0,7" (formato locale) sia "0.7" (formato invariante) }
    class function TryParseFloat(const AText: string; out AValue: Double): Boolean; static;
    class function ParseModels(const AContent: string): TArray<string>; static;
    class function ExtractErrorMessage(const AContent: string): string; static;
    class function TryFetchModels(const ABaseUrl, AApiKey: string; const ATimeout: Integer;
      out AModels: TArray<string>; out AError: string): Boolean; static;
  end;

implementation

{ --------------------------------------------------------------------------
  Small JSON helpers
  -------------------------------------------------------------------------- }

function TryParseObject(const AText: string; out AValue: TJSONObject): Boolean;
var
  LJson: TJSONValue;
begin
  AValue := nil;
  if AText.Trim.IsEmpty then
  begin
    Result := False;
    Exit;
  end;

  try
    LJson := TJSONObject.ParseJSONValue(AText);
  except
    LJson := nil;
  end;

  if LJson is TJSONObject then
  begin
    AValue := TJSONObject(LJson);
    Result := True;
  end
  else
  begin
    LJson.Free;
    Result := False;
  end;
end;

function JsonStr(const AObject: TJSONObject; const AName: string): string;
var
  LValue: TJSONValue;
begin
  Result := EmptyStr;
  if AObject = nil then
    Exit;

  LValue := AObject.GetValue(AName);
  if (LValue <> nil) and not (LValue is TJSONNull) then
    Result := LValue.Value;
end;

// 'content' is normally a string, but multimodal models may return an array of
// parts (type/text pairs) that has to be flattened.
function JsonText(const AValue: TJSONValue): string;
var
  LItem: TJSONValue;
  LText: TStringBuilder;
begin
  Result := EmptyStr;
  if AValue = nil then
    Exit;

  if AValue is TJSONArray then
  begin
    LText := TStringBuilder.Create;
    try
      for LItem in TJSONArray(AValue) do
        if LItem is TJSONObject then
          LText.Append(JsonStr(TJSONObject(LItem), 'text'))
        else if not (LItem is TJSONNull) then
          LText.Append(LItem.Value);
      Result := LText.ToString;
    finally
      LText.Free;
    end;
  end
  else if not (AValue is TJSONNull) then
    Result := AValue.Value;
end;

{ TOpenRouterCall }

constructor TOpenRouterCall.Create;
begin
  inherited Create;
  FClient := TRESTClient.Create(nil);
  FClient.ContentType := ctAPPLICATION_JSON;
  FClient.RaiseExceptionOn500 := False;

  FResponse := TRESTResponse.Create(nil);
  FRequest := TRESTRequest.Create(nil);
  FRequest.Client := FClient;
  FRequest.Response := FResponse;
  FRequest.SynchronizedEvents := False;
end;

destructor TOpenRouterCall.Destroy;
begin
  FRequest.Free;
  FResponse.Free;
  FClient.Free;
  inherited;
end;

{ TOpenRouterAIRestClient }

constructor TOpenRouterAIRestClient.Create;
begin
  inherited Create;
  FNotifyList := TList<IOTAAIServicesNotifier>.Create;
  FNotifyLock := TCriticalSection.Create;
  FCalls := TList<TOpenRouterCall>.Create;
  FCallLock := TCriticalSection.Create;

  FBaseURL := cOpenRouterAI_def_BaseUrl;
  FModel := cOpenRouterAI_def_Model;
  FAppTitle := cOpenRouterAI_def_AppTitle;
  FTimeOut := cOpenRouterAI_Def_Timeout;
  FTemperature := cOpenRouterAI_def_Temperature;
  FMaxTokens := cOpenRouterAI_def_MaxTokens;
end;

destructor TOpenRouterAIRestClient.Destroy;
begin
  FShutDown := True;
  DoCancel;

  { The pending calls are owned by their own completion handlers, so the list
    is only released, never the calls themselves. }
  FCallLock.Enter;
  try
    FCalls.Free;
    FCalls := nil;
  finally
    FCallLock.Leave;
  end;

  FNotifyList.Free;
  FNotifyLock.Free;
  FCallLock.Free;
  inherited;
end;

procedure TOpenRouterAIRestClient.AddCall(const ACall: TOpenRouterCall);
begin
  FCallLock.Enter;
  try
    if (FCalls <> nil) and not FShutDown then
      FCalls.Add(ACall);
  finally
    FCallLock.Leave;
  end;
end;

procedure TOpenRouterAIRestClient.RemoveCall(const ACall: TOpenRouterCall);
begin
  FCallLock.Enter;
  try
    if (FCalls <> nil) and not FShutDown then
      FCalls.Remove(ACall);
  finally
    FCallLock.Leave;
  end;
end;

procedure TOpenRouterAIRestClient.DoCancel;
var
  LCall: TOpenRouterCall;
begin
  FCallLock.Enter;
  try
    if FCalls <> nil then
      for LCall in FCalls do
        try
          if LCall <> nil then
            LCall.Request.Cancel;
        except
          { A request that already completed cannot be cancelled: ignore }
        end;
  finally
    FCallLock.Leave;
  end;
end;

function TOpenRouterAIRestClient.AddNotifier(
  const ANotifier: IOTAAIServicesNotifier): Integer;
begin
  FNotifyLock.Enter;
  try
    Result := FNotifyList.Add(ANotifier);
  finally
    FNotifyLock.Leave;
  end;
end;

procedure TOpenRouterAIRestClient.RemoveNotifier(const AIndex: Integer);
begin
  FNotifyLock.Enter;
  try
    { The index returned by AddNotifier must stay valid for the other
      notifiers, so the slot is cleared and not removed from the list. }
    if (AIndex >= 0) and (AIndex < FNotifyList.Count) then
      FNotifyList[AIndex] := nil;
  finally
    FNotifyLock.Leave;
  end;
end;

function TOpenRouterAIRestClient.SnapshotNotifiers: TArray<IOTAAIServicesNotifier>;
begin
  FNotifyLock.Enter;
  try
    Result := FNotifyList.ToArray;
  finally
    FNotifyLock.Leave;
  end;
end;

procedure TOpenRouterAIRestClient.NotifyAnswer(const AMessage: string;
  const ARequestID: TGUID);
var
  LNotifier: IOTAAIServicesNotifier;
begin
  if FShutDown then
    Exit;
  for LNotifier in SnapshotNotifiers do
    if LNotifier <> nil then
      LNotifier.Answer(AMessage, ARequestID);
end;

procedure TOpenRouterAIRestClient.NotifyError(const AMessage: string;
  const ARequestID: TGUID);
var
  LNotifier: IOTAAIServicesNotifier;
begin
  if FShutDown then
    Exit;
  for LNotifier in SnapshotNotifiers do
    if LNotifier <> nil then
      LNotifier.Error(AMessage, ARequestID);
end;

procedure TOpenRouterAIRestClient.NotifyModels(const AModels: TArray<string>;
  const ARequestID: TGUID);
var
  LNotifier: IOTAAIServicesNotifier;
begin
  if FShutDown then
    Exit;
  for LNotifier in SnapshotNotifiers do
    if LNotifier <> nil then
      LNotifier.ModelsLoaded(AModels, ARequestID);
end;

procedure TOpenRouterAIRestClient.NotifyImage(const AImageUrl: string;
  const ARequestID: TGUID);
var
  LNotifier: IOTAAIServicesNotifier;
  LComma: Integer;
  LStream: TMemoryStream;
  LBytes: TBytes;
begin
  if FShutDown then
    Exit;

  if AImageUrl.Trim.IsEmpty then
  begin
    NotifyError(cOpenRouterAI_Msg_NoImage, ARequestID);
    Exit;
  end;

  { Image models usually answer with a base64 data URI, but a plain URL is
    possible as well. }
  if AImageUrl.Trim.StartsWith('data:', True) then
  begin
    LComma := AImageUrl.IndexOf(',');
    if LComma < 0 then
    begin
      NotifyError(cOpenRouterAI_Msg_ImageBadData, ARequestID);
      Exit;
    end;

    try
      LBytes := TNetEncoding.Base64.DecodeStringToBytes(AImageUrl.Substring(LComma + 1));
    except
      on E: Exception do
      begin
        NotifyError(Format('%s (%s)', [cOpenRouterAI_Msg_ImageBadData, E.Message]), ARequestID);
        Exit;
      end;
    end;

    LStream := TMemoryStream.Create;
    try
      if Length(LBytes) > 0 then
        LStream.WriteBuffer(LBytes[0], Length(LBytes));
      LStream.Position := 0;

      for LNotifier in SnapshotNotifiers do
        if LNotifier <> nil then
          LNotifier.ImageLoaded(TStream(LStream), ARequestID);
    finally
      LStream.Free;
    end;
    Exit;
  end;

  for LNotifier in SnapshotNotifiers do
    if LNotifier <> nil then
      LNotifier.ImageURlLoaded(TArray<string>.Create(AImageUrl), ARequestID);
end;

function TOpenRouterAIRestClient.CheckApiKey(const ARequestID: TGUID): Boolean;
begin
  Result := not FApiKey.Trim.IsEmpty;
  if not Result then
    NotifyError(cOpenRouterAI_Msg_CheckAPI, ARequestID);
end;

function TOpenRouterAIRestClient.CheckStatus(const ACall: TOpenRouterCall;
  const ARequestID: TGUID): Boolean;
var
  LError: string;
  LCode: Integer;
begin
  LCode := ACall.Response.StatusCode;
  Result := (LCode >= 200) and (LCode < 300);
  if Result then
    Exit;

  LError := ExtractErrorMessage(ACall.Response.Content);
  if LError.IsEmpty then
    LError := ACall.Response.StatusText;
  NotifyError(Format(cOpenRouterAI_Msg_HttpError, [LCode, LError]), ARequestID);
end;

function TOpenRouterAIRestClient.ExecuteCall(const ABaseUrl: string;
  const AHttpMethod: TRESTRequestMethod; const ABody: TJSONObject;
  const ARequestID: TGUID; const AOnSuccess: TProc<TOpenRouterCall>): Boolean;
var
  LCall: TOpenRouterCall;
begin
  Result := False;

  LCall := TOpenRouterCall.Create;
  try
    LCall.Client.BaseURL := ABaseUrl;
    LCall.Request.Method := AHttpMethod;
    LCall.Request.Timeout := FTimeOut;
    LCall.Request.Accept := cOpenRouterAI_ContentType;

    if not FApiKey.Trim.IsEmpty then
      LCall.Request.Params.AddHeader('Authorization',
        'Bearer ' + NormalizeApiKey(FApiKey)).Options := [poDoNotEncode];
    if not FSiteURL.Trim.IsEmpty then
      LCall.Request.Params.AddHeader('HTTP-Referer', FSiteURL.Trim).Options := [poDoNotEncode];
    if not FAppTitle.Trim.IsEmpty then
      LCall.Request.Params.AddHeader('X-Title', FAppTitle.Trim).Options := [poDoNotEncode];

    if ABody <> nil then
      LCall.Request.AddBody(ABody.ToJSON, ctAPPLICATION_JSON);

    AddCall(LCall);

    { ASynchronized = True: the completion handler runs in the main thread, so
      the notifiers are called from the main thread and can touch the UI. }
    LCall.Request.ExecuteAsync(
      procedure
      begin
        RemoveCall(LCall);
        try
          try
            AOnSuccess(LCall);
          except
            on E: Exception do
              NotifyError(E.Message, ARequestID);
          end;
        finally
          LCall.Free;
        end;
      end,
      True,
      True,
      procedure(AObject: TObject)
      begin
        RemoveCall(LCall);
        try
          if AObject is Exception then
            NotifyError(Exception(AObject).Message, ARequestID)
          else
            NotifyError(cOpenRouterAI_Msg_NoAnswer, ARequestID);
        finally
          LCall.Free;
        end;
      end);

    Result := True;
  except
    on E: Exception do
    begin
      RemoveCall(LCall);
      LCall.Free;
      NotifyError(E.Message, ARequestID);
    end;
  end;

  { ExecuteCall takes ownership of the request body }
  ABody.Free;
end;

function TOpenRouterAIRestClient.BuildChatBody(const APrompt, ASystemPrompt: string;
  const AWantImage: Boolean): TJSONObject;
var
  LMessages: TJSONArray;
  LModalities: TJSONArray;
  LMessage: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONObject;
  LToolParams: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('model', FModel.Trim);
  Result.AddPair('stream', TJSONBool.Create(False));

  LMessages := TJSONArray.Create;
  if not ASystemPrompt.Trim.IsEmpty then
  begin
    LMessage := TJSONObject.Create;
    LMessage.AddPair('role', 'system');
    LMessage.AddPair('content', ASystemPrompt);
    LMessages.AddElement(LMessage);
  end;

  LMessage := TJSONObject.Create;
  LMessage.AddPair('role', 'user');
  LMessage.AddPair('content', APrompt);
  LMessages.AddElement(LMessage);

  Result.AddPair('messages', LMessages);

  { OpenRouter server tools. They are executed by OpenRouter itself (nothing to
    do on our side) and the model decides whether to use them, so the request
    body is the only thing needed. Text requests only: an image request has no
    use for them. }
  if not AWantImage and (FWebSearch or FWebFetch) then
  begin
    LTools := TJSONArray.Create;

    if FWebSearch then
    begin
      LToolParams := TJSONObject.Create;
      LToolParams.AddPair('max_results',
        TJSONNumber.Create(cOpenRouterAI_WebSearchMaxResults));
      LToolParams.AddPair('max_uses',
        TJSONNumber.Create(cOpenRouterAI_WebSearchMaxUses));

      LTool := TJSONObject.Create;
      LTool.AddPair('type', cOpenRouterAI_Tool_WebSearch);
      LTool.AddPair('parameters', LToolParams);
      LTools.AddElement(LTool);
    end;

    if FWebFetch then
    begin
      LTool := TJSONObject.Create;
      LTool.AddPair('type', cOpenRouterAI_Tool_WebFetch);
      LTools.AddElement(LTool);
    end;

    Result.AddPair('tools', LTools);

    { Spend cap: number of tool steps allowed for this request. OpenRouter
      defaults to 30, which on a slow free model can outlast the timeout. }
    Result.AddPair('max_tool_calls',
      TJSONNumber.Create(cOpenRouterAI_MaxToolCalls));
  end;

  { Sampling parameters are meaningless for image models, and some providers
    reject parameters they do not support: send them for text models only. }
  if not AWantImage then
  begin
    if FTemperature >= 0 then
      Result.AddPair('temperature', TJSONNumber.Create(FTemperature));
    if FMaxTokens > 0 then
      Result.AddPair('max_tokens', TJSONNumber.Create(FMaxTokens));
  end
  else
  begin
    LModalities := TJSONArray.Create;
    LModalities.Add('image');
    LModalities.Add('text');
    Result.AddPair('modalities', LModalities);
  end;
end;

function TOpenRouterAIRestClient.DoChat(const APrompt: string;
  const ARequestID: TGUID): Boolean;
begin
  if not CheckApiKey(ARequestID) then
  begin
    Result := False;
    Exit;
  end;

  Result := ExecuteCall(FBaseURL, rmPOST, BuildChatBody(APrompt, FSystemPrompt, False),
    ARequestID,
    procedure(ACall: TOpenRouterCall)
    begin
      HandleChatResponse(ACall, ARequestID);
    end);
end;

function TOpenRouterAIRestClient.DoInstruction(const AInput, AInstruction: string;
  const ARequestID: TGUID): Boolean;
begin
  if not CheckApiKey(ARequestID) then
  begin
    Result := False;
    Exit;
  end;

  Result := ExecuteCall(FBaseURL, rmPOST, BuildChatBody(AInput, AInstruction, False),
    ARequestID,
    procedure(ACall: TOpenRouterCall)
    begin
      HandleChatResponse(ACall, ARequestID);
    end);
end;

function TOpenRouterAIRestClient.DoGenerateImage(const APrompt: string;
  const ARequestID: TGUID): Boolean;
begin
  if not CheckApiKey(ARequestID) then
  begin
    Result := False;
    Exit;
  end;

  Result := ExecuteCall(FBaseURL, rmPOST, BuildChatBody(APrompt, FSystemPrompt, True),
    ARequestID,
    procedure(ACall: TOpenRouterCall)
    begin
      HandleChatResponse(ACall, ARequestID);
    end);
end;

function TOpenRouterAIRestClient.DoLoadModels(const ARequestID: TGUID): Boolean;
begin
  { /api/v1/models is public: no API key required }
  Result := ExecuteCall(GetModelsURL, rmGET, nil, ARequestID,
    procedure(ACall: TOpenRouterCall)
    begin
      HandleModelsResponse(ACall, ARequestID);
    end);
end;

procedure TOpenRouterAIRestClient.HandleChatResponse(const ACall: TOpenRouterCall;
  const ARequestID: TGUID);
var
  LJson: TJSONObject;
  LChoices: TJSONValue;
  LChoice: TJSONObject;
  LMessage: TJSONValue;
  LImages: TJSONValue;
  LItem: TJSONValue;
  LImageUrl: TJSONValue;
  LContent: string;
  LImage: string;
begin
  if not CheckStatus(ACall, ARequestID) then
    Exit;

  if not TryParseObject(ACall.Response.Content, LJson) then
  begin
    NotifyError(Format(cOpenRouterAI_Msg_UnexpectedResponse, [ACall.Response.StatusText]), ARequestID);
    Exit;
  end;

  try
    LChoices := LJson.GetValue('choices');
    if not (LChoices is TJSONArray) or (TJSONArray(LChoices).Count = 0) then
    begin
      NotifyError(Format(cOpenRouterAI_Msg_UnexpectedResponse, [JsonStr(LJson, 'id')]), ARequestID);
      Exit;
    end;

    if not (TJSONArray(LChoices).Items[0] is TJSONObject) then
    begin
      NotifyError(Format(cOpenRouterAI_Msg_UnexpectedResponse, [JsonStr(LJson, 'id')]), ARequestID);
      Exit;
    end;
    LChoice := TJSONObject(TJSONArray(LChoices).Items[0]);

    LMessage := LChoice.GetValue('message');
    if not (LMessage is TJSONObject) then
    begin
      NotifyError(Format(cOpenRouterAI_Msg_UnexpectedResponse, [JsonStr(LJson, 'id')]), ARequestID);
      Exit;
    end;

    LContent := JsonText(TJSONObject(LMessage).GetValue('content'));

    LImage := EmptyStr;
    LImages := TJSONObject(LMessage).GetValue('images');
    if LImages is TJSONArray then
      for LItem in TJSONArray(LImages) do
      begin
        if not (LItem is TJSONObject) then
          Continue;
        LImageUrl := TJSONObject(LItem).GetValue('image_url');
        if LImageUrl is TJSONObject then
          LImage := JsonStr(TJSONObject(LImageUrl), 'url')
        else
          LImage := JsonStr(TJSONObject(LItem), 'url');
        if not LImage.IsEmpty then
          Break;
      end;

    if not LImage.IsEmpty then
      NotifyImage(LImage, ARequestID);

    if LContent.Trim.IsEmpty then
    begin
      if LImage.IsEmpty then
        NotifyError(cOpenRouterAI_Msg_NoAnswer, ARequestID);
    end
    else
      NotifyAnswer(LContent, ARequestID);
  finally
    LJson.Free;
  end;
end;

procedure TOpenRouterAIRestClient.HandleModelsResponse(const ACall: TOpenRouterCall;
  const ARequestID: TGUID);
var
  LModels: TArray<string>;
begin
  if not CheckStatus(ACall, ARequestID) then
    Exit;

  LModels := ParseModels(ACall.Response.Content);
  if Length(LModels) = 0 then
    NotifyError(cOpenRouterAI_Msg_NoModels, ARequestID)
  else
    NotifyModels(LModels, ARequestID);
end;

function TOpenRouterAIRestClient.GetModelsURL: string;
begin
  Result := GetModelsURLFrom(FBaseURL);
end;

class function TOpenRouterAIRestClient.GetModelsURLFrom(const ABaseUrl: string): string;
const
  cChatSuffix = '/chat/completions';
var
  LUrl: string;
begin
  LUrl := ABaseUrl.Trim;
  if LUrl.EndsWith(cChatSuffix, True) then
    LUrl := LUrl.Substring(0, LUrl.Length - Length(cChatSuffix))
  else if LUrl.EndsWith('/') then
    LUrl := LUrl.Substring(0, LUrl.Length - 1);

  Result := LUrl + '/models';
end;

class function TOpenRouterAIRestClient.NormalizeApiKey(const AValue: string): string;
var
  LValue: string;
begin
  { A copy & paste from a web page or from an HTTP header often carries line
    breaks and the "Bearer " prefix. The Authorization header below adds
    "Bearer " itself, so both would be sent twice and OpenRouter answers 401. }
  LValue := AValue.Trim;
  LValue := StringReplace(LValue, #13, '', [rfReplaceAll]);
  LValue := StringReplace(LValue, #10, '', [rfReplaceAll]);
  LValue := StringReplace(LValue, #9, '', [rfReplaceAll]);

  if LValue.StartsWith('Bearer ', True) then
    LValue := LValue.Substring(Length('Bearer ')).Trim;

  Result := LValue;
end;

class function TOpenRouterAIRestClient.TryParseFloat(const AText: string; out AValue: Double): Boolean;
var
  LInvariant: TFormatSettings;
begin
  LInvariant := TFormatSettings.Invariant;
  Result := TryStrToFloat(AText, AValue) or TryStrToFloat(AText, AValue, LInvariant);
end;

class function TOpenRouterAIRestClient.ParseModels(const AContent: string): TArray<string>;
var
  LJson: TJSONObject;
  LData: TJSONValue;
  LItem: TJSONValue;
  LId: string;
  LList: TList<string>;
begin
  LList := TList<string>.Create;
  try
    if TryParseObject(AContent, LJson) then
    try
      LData := LJson.GetValue('data');
      if LData is TJSONArray then
        for LItem in TJSONArray(LData) do
        begin
          if not (LItem is TJSONObject) then
            Continue;
          LId := JsonStr(TJSONObject(LItem), 'id');
          if not LId.Trim.IsEmpty then
            LList.Add(LId);
        end;
    finally
      LJson.Free;
    end;

    LList.Sort;
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

class function TOpenRouterAIRestClient.ExtractErrorMessage(const AContent: string): string;
var
  LJson: TJSONObject;
  LError: TJSONValue;
begin
  Result := EmptyStr;
  if TryParseObject(AContent, LJson) then
  try
    LError := LJson.GetValue('error');
    if LError is TJSONObject then
    begin
      Result := JsonStr(TJSONObject(LError), 'message');
      if Result.IsEmpty then
        Result := JsonStr(TJSONObject(LError), 'code');
    end
    else if (LError <> nil) and not (LError is TJSONNull) then
      Result := LError.Value
    else
      Result := JsonStr(LJson, 'message');
  finally
    LJson.Free;
  end
  else
    Result := AContent.Trim;

  if Result.Length > 1000 then
    Result := Result.Substring(0, 1000) + '...';
end;

class function TOpenRouterAIRestClient.TryFetchModels(const ABaseUrl, AApiKey: string;
  const ATimeout: Integer; out AModels: TArray<string>; out AError: string): Boolean;
var
  LClient: TRESTClient;
  LRequest: TRESTRequest;
  LResponse: TRESTResponse;
begin
  AModels := nil;
  AError := EmptyStr;
  Result := False;

  LClient := TRESTClient.Create(nil);
  LRequest := TRESTRequest.Create(nil);
  LResponse := TRESTResponse.Create(nil);
  try
    LClient.BaseURL := ABaseUrl;
    LClient.ContentType := ctAPPLICATION_JSON;
    LClient.RaiseExceptionOn500 := False;

    LRequest.Client := LClient;
    LRequest.Response := LResponse;
    LRequest.Method := rmGET;
    LRequest.Timeout := ATimeout;
    LRequest.Accept := cOpenRouterAI_ContentType;
    if not AApiKey.Trim.IsEmpty then
      LRequest.Params.AddHeader('Authorization',
        'Bearer ' + NormalizeApiKey(AApiKey)).Options := [poDoNotEncode];

    try
      LRequest.Execute;
    except
      on E: Exception do
      begin
        AError := E.Message;
        Exit;
      end;
    end;

    if (LResponse.StatusCode < 200) or (LResponse.StatusCode >= 300) then
    begin
      AError := ExtractErrorMessage(LResponse.Content);
      if AError.IsEmpty then
        AError := Format(cOpenRouterAI_Msg_HttpError,
          [LResponse.StatusCode, LResponse.StatusText]);
      Exit;
    end;

    AModels := ParseModels(LResponse.Content);
    Result := Length(AModels) > 0;
    if not Result then
      AError := cOpenRouterAI_Msg_NoModels;
  finally
    LRequest.Free;
    LResponse.Free;
    LClient.Free;
  end;
end;

end.
