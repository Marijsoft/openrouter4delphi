object Frame_OpenRouterSetting: TFrame_OpenRouterSetting
  Left = 0
  Top = 0
  Width = 455
  Height = 380
  Align = alClient
  Color = clWindow
  ParentBackground = False
  ParentColor = False
  TabOrder = 0
  object Chk_Enabled: TCheckBox
    Left = 8
    Top = 8
    Width = 439
    Height = 17
    Anchors = [akLeft, akTop, akRight]
    Caption = 'Enabled'
    TabOrder = 0
  end
  object Edt_BaseURL: TLabeledEdit
    Left = 8
    Top = 48
    Width = 439
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    EditLabel.Width = 150
    EditLabel.Height = 15
    EditLabel.Caption = 'Base URL (chat completions)'
    LabelSpacing = 3
    TabOrder = 1
    Text = ''
  end
  object Edt_ApiKey: TLabeledEdit
    Left = 8
    Top = 90
    Width = 340
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    Hint = 
      'Incolla solo la chiave, senza "Bearer": inizia con sk-or-v1-...'
    EditLabel.Width = 52
    EditLabel.Height = 15
    EditLabel.Caption = 'API key'
    LabelSpacing = 3
    ParentShowHint = False
    PasswordChar = '*'
    ShowHint = True
    TabOrder = 2
    Text = ''
  end
  object Btn_GetApiKey: TButton
    Left = 356
    Top = 90
    Width = 91
    Height = 25
    Anchors = [akTop, akRight]
    Caption = 'API key...'
    TabOrder = 3
    OnClick = Btn_GetApiKeyClick
  end
  object Lbl_Model: TLabel
    Left = 8
    Top = 126
    Width = 34
    Height = 15
    Caption = 'Model'
  end
  object Cmb_Model: TComboBox
    Left = 8
    Top = 142
    Width = 340
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    TabOrder = 4
    Text = ''
  end
  object Btn_LoadModels: TButton
    Left = 356
    Top = 140
    Width = 91
    Height = 25
    Anchors = [akTop, akRight]
    Caption = 'Load models'
    TabOrder = 5
    OnClick = Btn_LoadModelsClick
  end
  object Edt_Timeout: TLabeledEdit
    Left = 8
    Top = 186
    Width = 140
    Height = 23
    EditLabel.Width = 72
    EditLabel.Height = 15
    EditLabel.Caption = 'Timeout (ms)'
    LabelSpacing = 3
    TabOrder = 6
    Text = '120000'
  end
  object Edt_Temperature: TLabeledEdit
    Left = 156
    Top = 186
    Width = 140
    Height = 23
    EditLabel.Width = 68
    EditLabel.Height = 15
    EditLabel.Caption = 'Temperature'
    LabelSpacing = 3
    TabOrder = 7
    Text = '0.2'
  end
  object Edt_MaxTokens: TLabeledEdit
    Left = 304
    Top = 186
    Width = 143
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    EditLabel.Width = 62
    EditLabel.Height = 15
    EditLabel.Caption = 'Max tokens'
    LabelSpacing = 3
    TabOrder = 8
    Text = ''
  end
  object Lbl_Tools: TLabel
    Left = 8
    Top = 214
    Width = 226
    Height = 15
    Caption = 'Tools (eseguiti da OpenRouter, opzionali)'
  end
  object Chk_WebSearch: TCheckBox
    Left = 8
    Top = 232
    Width = 200
    Height = 17
    Hint = 
      'Il modello decide quando cercare sul web. Ogni ricerca costa circa 0.007 USD piu i token.'
    Caption = 'Web search'
    ParentShowHint = False
    ShowHint = True
    TabOrder = 9
  end
  object Chk_WebFetch: TCheckBox
    Left = 216
    Top = 232
    Width = 200
    Height = 17
    Hint = 'Permette al modello di leggere il contenuto di un URL o di un PDF.'
    Caption = 'Web fetch'
    ParentShowHint = False
    ShowHint = True
    TabOrder = 10
  end
  object Lbl_SystemPrompt: TLabel
    Left = 8
    Top = 256
    Width = 301
    Height = 15
    Caption = 'System prompt (editable, sent with every request)'
  end
  object Mem_SystemPrompt: TMemo
    Left = 8
    Top = 274
    Width = 439
    Height = 98
    Anchors = [akLeft, akTop, akRight, akBottom]
    ScrollBars = ssVertical
    TabOrder = 11
  end
end
