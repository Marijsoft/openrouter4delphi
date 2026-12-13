unit OpenRouterPlugin.Setting;

{ Settings frame shown by the RAD Studio AI engine for the OpenRouter plugin.
  The values are stored in HKCU\software\MarijSoftAIPlugins\OpenRouter. }

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, System.SysUtils, System.Variants,
  System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.Mask,
  Vcl.ExtCtrls, System.Win.Registry, System.RegularExpressions,
  ToolsAPI.AI, OpenRouterPlugin.Consts, OpenRouterPlugin.Controller;

type
  TFrame_OpenRouterSetting = class(TFrame, IOTAAIPluginSetting)
    Chk_Enabled: TCheckBox;
    Edt_BaseURL: TLabeledEdit;
    Edt_ApiKey: TLabeledEdit;
    Btn_GetApiKey: TButton;
    Lbl_Model: TLabel;
    Cmb_Model: TComboBox;
    Btn_LoadModels: TButton;
    Edt_Timeout: TLabeledEdit;
    Edt_Temperature: TLabeledEdit;
    Edt_MaxTokens: TLabeledEdit;
    Lbl_SystemPrompt: TLabel;
    Mem_SystemPrompt: TMemo;
    Lbl_Tools: TLabel;
    Chk_WebSearch: TCheckBox;
    Chk_WebFetch: TCheckBox;
    procedure Btn_GetApiKeyClick(Sender: TObject);
    procedure Btn_LoadModelsClick(Sender: TObject);
  private
    FInitialEnabled: Boolean;
    FInitialBaseURL: string;
    FInitialApiKey: string;
    FInitialModel: string;
    FInitialTimeout: string;
    FInitialTemperature: string;
    FInitialMaxTokens: string;
    FInitialSystemPrompt: string;
    FInitialWebSearch: Boolean;
    FInitialWebFetch: Boolean;
    { IOTAAIPluginSetting }
    function GetModified: Boolean;
    function GetPluginEnabled: Boolean;
  public
    class function GetRegKey: string;
    { IOTAAIPluginSetting }
    procedure LoadSettings;
    procedure SaveSettings;
    function ParameterValidations(var AErrorMsg: string): Boolean;
    property Modified: Boolean read GetModified;
    property PluginEnabled: Boolean read GetPluginEnabled;
  end;

implementation

{$R *.dfm}

{ TFrame_OpenRouterSetting }

class function TFrame_OpenRouterSetting.GetRegKey: string;
begin
  Result := cOpenRouterAI_RegKey;
end;

function TFrame_OpenRouterSetting.GetModified: Boolean;
begin
  Result := (Chk_Enabled.Checked <> FInitialEnabled) or
            (Edt_BaseURL.Text <> FInitialBaseURL) or
            (Edt_ApiKey.Text <> FInitialApiKey) or
            (Cmb_Model.Text <> FInitialModel) or
            (Edt_Timeout.Text <> FInitialTimeout) or
            (Edt_Temperature.Text <> FInitialTemperature) or
            (Edt_MaxTokens.Text <> FInitialMaxTokens) or
            (Mem_SystemPrompt.Text <> FInitialSystemPrompt) or
            (Chk_WebSearch.Checked <> FInitialWebSearch) or
            (Chk_WebFetch.Checked <> FInitialWebFetch);
end;

function TFrame_OpenRouterSetting.GetPluginEnabled: Boolean;
begin
  Result := Chk_Enabled.Checked;
end;

procedure TFrame_OpenRouterSetting.LoadSettings;
var
  LReg: TRegistry;
begin
  { Defaults for a first run }
  Chk_Enabled.Checked := False;
  Edt_BaseURL.Text := cOpenRouterAI_def_BaseUrl;
  Edt_ApiKey.Text := EmptyStr;
  Cmb_Model.Text := cOpenRouterAI_def_Model;
  Edt_Timeout.Text := cOpenRouterAI_Def_Timeout.ToString;
  Edt_Temperature.Text := FormatFloat('0.0#', cOpenRouterAI_def_Temperature,
    TFormatSettings.Invariant);
  Edt_MaxTokens.Text := EmptyStr;
  Mem_SystemPrompt.Text := cOpenRouterAI_def_SystemPrompt;
  Chk_WebSearch.Checked := False;
  Chk_WebFetch.Checked := False;

  LReg := TRegistry.Create;
  try
    LReg.RootKey := HKEY_CURRENT_USER;
    if LReg.OpenKey(GetRegKey, False) then
    begin
      if LReg.ValueExists(cOpenRouterAI_RegKey_Enabled) then
        Chk_Enabled.Checked := LReg.ReadBool(cOpenRouterAI_RegKey_Enabled);
      if LReg.ValueExists(cOpenRouterAI_RegKey_BaseURL) then
        Edt_BaseURL.Text := LReg.ReadString(cOpenRouterAI_RegKey_BaseURL);
      { The API key is stored as plain text; encrypt it here if you need to. }
      if LReg.ValueExists(cOpenRouterAI_RegKey_ApiKey) then
        Edt_ApiKey.Text := LReg.ReadString(cOpenRouterAI_RegKey_ApiKey);
      if LReg.ValueExists(cOpenRouterAI_RegKey_Model) then
        Cmb_Model.Text := LReg.ReadString(cOpenRouterAI_RegKey_Model);
      if LReg.ValueExists(cOpenRouterAI_RegKey_Timeout) then
        Edt_Timeout.Text := LReg.ReadInteger(cOpenRouterAI_RegKey_Timeout).ToString;
      if LReg.ValueExists(cOpenRouterAI_RegKey_Temperature) then
        Edt_Temperature.Text := LReg.ReadString(cOpenRouterAI_RegKey_Temperature);
      if LReg.ValueExists(cOpenRouterAI_RegKey_MaxTokens) then
        Edt_MaxTokens.Text := LReg.ReadString(cOpenRouterAI_RegKey_MaxTokens);
      if LReg.ValueExists(cOpenRouterAI_RegKey_SystemPrompt) then
        Mem_SystemPrompt.Text := LReg.ReadString(cOpenRouterAI_RegKey_SystemPrompt);
      if LReg.ValueExists(cOpenRouterAI_RegKey_WebSearch) then
        Chk_WebSearch.Checked := LReg.ReadBool(cOpenRouterAI_RegKey_WebSearch);
      if LReg.ValueExists(cOpenRouterAI_RegKey_WebFetch) then
        Chk_WebFetch.Checked := LReg.ReadBool(cOpenRouterAI_RegKey_WebFetch);
      LReg.CloseKey;
    end;
  finally
    LReg.Free;
  end;

  FInitialEnabled := Chk_Enabled.Checked;
  FInitialBaseURL := Edt_BaseURL.Text;
  FInitialApiKey := Edt_ApiKey.Text;
  FInitialModel := Cmb_Model.Text;
  FInitialTimeout := Edt_Timeout.Text;
  FInitialTemperature := Edt_Temperature.Text;
  FInitialMaxTokens := Edt_MaxTokens.Text;
  FInitialSystemPrompt := Mem_SystemPrompt.Text;
  FInitialWebSearch := Chk_WebSearch.Checked;
  FInitialWebFetch := Chk_WebFetch.Checked;
end;

procedure TFrame_OpenRouterSetting.SaveSettings;
var
  LReg: TRegistry;
begin
  LReg := TRegistry.Create;
  try
    LReg.RootKey := HKEY_CURRENT_USER;
    if LReg.OpenKey(GetRegKey, True) then
    begin
      LReg.WriteBool(cOpenRouterAI_RegKey_Enabled, Chk_Enabled.Checked);
      LReg.WriteString(cOpenRouterAI_RegKey_BaseURL, string(Edt_BaseURL.Text).Trim);
      LReg.WriteString(cOpenRouterAI_RegKey_ApiKey,
        TOpenRouterAIRestClient.NormalizeApiKey(string(Edt_ApiKey.Text)));
      LReg.WriteString(cOpenRouterAI_RegKey_Model, string(Cmb_Model.Text).Trim);
      LReg.WriteInteger(cOpenRouterAI_RegKey_Timeout,
        StrToIntDef(string(Edt_Timeout.Text).Trim, cOpenRouterAI_Def_Timeout));
      LReg.WriteString(cOpenRouterAI_RegKey_Temperature, string(Edt_Temperature.Text).Trim);
      LReg.WriteString(cOpenRouterAI_RegKey_MaxTokens, string(Edt_MaxTokens.Text).Trim);
      LReg.WriteString(cOpenRouterAI_RegKey_SystemPrompt, Mem_SystemPrompt.Text);
      LReg.WriteBool(cOpenRouterAI_RegKey_WebSearch, Chk_WebSearch.Checked);
      LReg.WriteBool(cOpenRouterAI_RegKey_WebFetch, Chk_WebFetch.Checked);
      LReg.CloseKey;
    end;
  finally
    LReg.Free;
  end;
end;

function TFrame_OpenRouterSetting.ParameterValidations(var AErrorMsg: string): Boolean;
var
  LValue: Integer;
  LFloat: Double;
begin
  Result := False;
  AErrorMsg := EmptyStr;

  if string(Edt_BaseURL.Text).Trim.IsEmpty then
  begin
    AErrorMsg := cOpenRouterAI_Msg_BaseURL;
    Exit;
  end;

  if not TRegEx.IsMatch(string(Edt_BaseURL.Text).Trim, cOpenRouterAI_URLRegex) then
  begin
    AErrorMsg := cOpenRouterAI_Msg_InvalidURL;
    Exit;
  end;

  if string(Edt_ApiKey.Text).Trim.IsEmpty then
  begin
    AErrorMsg := cOpenRouterAI_Msg_APIKey;
    Exit;
  end;

  if string(Cmb_Model.Text).Trim.IsEmpty then
  begin
    AErrorMsg := cOpenRouterAI_Msg_Model;
    Exit;
  end;

  if not TryStrToInt(string(Edt_Timeout.Text).Trim, LValue) or (LValue <= 0) then
  begin
    AErrorMsg := cOpenRouterAI_Msg_Timeout;
    Exit;
  end;

  if not string(Edt_Temperature.Text).Trim.IsEmpty then
  begin
    if not TOpenRouterAIRestClient.TryParseFloat(string(Edt_Temperature.Text).Trim, LFloat) or (LFloat < 0) or (LFloat > 2) then
    begin
      AErrorMsg := cOpenRouterAI_Msg_Temperature;
      Exit;
    end;
  end;

  if not string(Edt_MaxTokens.Text).Trim.IsEmpty then
  begin
    if not TryStrToInt(string(Edt_MaxTokens.Text).Trim, LValue) or (LValue < 0) then
    begin
      AErrorMsg := cOpenRouterAI_Msg_MaxTokens;
      Exit;
    end;
  end;

  Result := True;
end;

{ Opens the OpenRouter page where a new API key can be created, in the default
  browser. Nothing is sent to the network by the IDE itself. }
procedure TFrame_OpenRouterSetting.Btn_GetApiKeyClick(Sender: TObject);
var
  LUrl: string;
  LResult: NativeUInt;
begin
  LUrl := cOpenRouterAI_KeysUrl;
  LResult := ShellExecute(0, 'open', PChar(LUrl), nil, nil, SW_SHOWNORMAL);
  if LResult <= 32 then
    { No default browser (or a shell error): show the address to copy. }
    MessageDlg(Format('Open this page in your browser to create an API key:'#13#10'%s',
      [LUrl]), mtInformation, [mbOK], 0);
end;

procedure TFrame_OpenRouterSetting.Btn_LoadModelsClick(Sender: TObject);
var
  LModels: TArray<string>;
  LModel: string;
  LError: string;
  LBaseURL: string;
begin
  LBaseURL := string(Edt_BaseURL.Text).Trim;
  if LBaseURL.IsEmpty then
    LBaseURL := cOpenRouterAI_def_BaseUrl;

  Btn_LoadModels.Enabled := False;
  Screen.Cursor := crHourGlass;
  try
    if TOpenRouterAIRestClient.TryFetchModels(
         TOpenRouterAIRestClient.GetModelsURLFrom(LBaseURL),
         Edt_ApiKey.Text, cOpenRouterAI_ModelsTimeout, LModels, LError) then
    begin
      Cmb_Model.Items.BeginUpdate;
      try
        Cmb_Model.Items.Clear;
        for LModel in LModels do
          Cmb_Model.Items.Add(LModel);
      finally
        Cmb_Model.Items.EndUpdate;
      end;

      if string(Cmb_Model.Text).Trim.IsEmpty then
        Cmb_Model.Text := cOpenRouterAI_def_Model;

      MessageDlg(Format('%d models loaded from OpenRouter.', [Length(LModels)]),
        mtInformation, [mbOK], 0);
    end
    else
      MessageDlg(LError, mtError, [mbOK], 0);
  finally
    Screen.Cursor := crDefault;
    Btn_LoadModels.Enabled := True;
  end;
end;

end.
