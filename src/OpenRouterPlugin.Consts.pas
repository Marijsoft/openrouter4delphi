unit OpenRouterPlugin.Consts;

{ Constants shared by every unit of the OpenRouter AI plugin.

  OpenRouter:
    API documentation: https://openrouter.ai/docs
    API keys:          https://openrouter.ai/keys
    Available models:  https://openrouter.ai/models

  The plugin talks to the OpenAI compatible endpoint of OpenRouter, so the
  model name must be the fully qualified OpenRouter id, e.g. 'openai/gpt-5.4-mini',
  'anthropic/claude-sonnet-5.5', 'cohere/north-mini-code:free', ... }

interface

const
  cOpenRouterAI_name = 'OpenRouter';

  cOpenRouterAI_def_BaseUrl = 'https://openrouter.ai/api/v1/chat/completions';
  cOpenRouterAI_def_Model = 'openai/gpt-5.4-mini';
  cOpenRouterAI_Def_Timeout = 120000;
  cOpenRouterAI_ModelsTimeout = 30000;
  cOpenRouterAI_KeysUrl = 'https://openrouter.ai/keys';

  { OpenRouter "server tools" (beta): OpenRouter executes them and returns the
    result to the model, so the plugin needs no tool loop - just the "tools"
    array in the request body. They are optional and off by default because a
    web search costs a few tenths of a cent plus the extra tokens. }
  cOpenRouterAI_Tool_WebSearch = 'openrouter:web_search';
  cOpenRouterAI_Tool_WebFetch = 'openrouter:web_fetch';
  cOpenRouterAI_WebSearchMaxResults = 3;   { risultati per ricerca (1-25) }
  cOpenRouterAI_WebSearchMaxUses = 3;      { ricerche per richiesta }
  cOpenRouterAI_MaxToolCalls = 3;          { passi totali (default OpenRouter: 30) }

  { Sampling parameters. The temperature has a default (0.2 is a good fit for
    code generation) and is always sent; cOpenRouterAI_NoTemperature is stored
    when the user leaves the field empty, which means "do not send the
    parameter" so the server default is used. A zero max tokens means the same
    for max_tokens. }
  cOpenRouterAI_def_Temperature = 0.2;
  cOpenRouterAI_NoTemperature = -1.0;
  cOpenRouterAI_def_MaxTokens = 0;

  { OpenRouter recommends (it is optional but used for the app leaderboard)
    sending a site URL and an application name with every request. Both are
    fixed: they are not exposed in the options page. }
  cOpenRouterAI_def_SiteURL = '';
  cOpenRouterAI_def_AppTitle = 'RAD Studio OpenRouter plugin';

  { Default system prompt. It is shown (and can be edited) in the plugin
    options and is sent as the first "system" message of every chat. }
  cOpenRouterAI_def_SystemPrompt =
    'You are an expert Delphi/Object Pascal developer working inside RAD Studio 13 (Florence, Delphi 13, compiler 37.0).' + #13#10 +
    #13#10 +
    'Rules:' + #13#10 +
    '- Reply with compilable Object Pascal for this version: never use units or APIs that were removed in Delphi 13, and never invent property or method names.' + #13#10 +
    '- Decide from the units already used in the snippet whether the code belongs to VCL or to FireMonkey; if it is not clear, give the VCL version and add one short line with the FireMonkey equivalent.' + #13#10 +
    '- Use fully qualified unit names with the framework prefix (Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, FMX.Forms, FMX.Controls, ...) and the modern RTL units (System.SysUtils, System.Classes, System.JSON, System.Net.HttpClient, System.Threading, System.Generics.Collections).' + #13#10 +
    '- Prefer modern language features: inline variables, string helpers, generics, records with methods, TArray<T>, for..in.' + #13#10 +
    '- Free every object you create (try..finally), use TObjectList<T> with OwnsObjects = True for lists of objects, and never leave GDI or OS handles open.' + #13#10 +
    '- Keep the main thread responsive: run long work in TTask or in a TThread and update the UI through TThread.Synchronize or TThread.Queue.' + #13#10 +
    '- Write 64-bit safe code: NativeInt/NativeUInt for pointers, no assumptions about the size of Integer or string.' + #13#10 +
    '- Handle errors with specific exception classes and user-friendly messages; never write an empty except block.' + #13#10 +
    '- Be concise: show only the code that changes, name the unit and where to paste it, then explain in one or two sentences. Skip the "here is the code" preamble.' + #13#10 +
    '- When web search is available, use it only for things that change over time (library versions, release notes, API changes, third-party components) and cite the sources; do not search for base language syntax you already know.' + #13#10 +
    '- If a requirement is ambiguous, state the assumption you made instead of guessing API names.';

  cOpenRouterAI_ContentType = 'application/json';
  cOpenRouterAI_URLRegex = '^((https?://[a-zA-Z0-9.-]+(:\d+)?(/.*)?)|(localhost(:\d+)?(/.*)?))$';

  { Messages }
  cOpenRouterAI_Msg_CheckAPI = 'The OpenRouter API key has not been set. Open the AI plugin settings and configure it.';
  cOpenRouterAI_Msg_NoAnswer = 'OpenRouter returned an empty answer.';
  cOpenRouterAI_Msg_NoModels = 'OpenRouter did not return any model.';
  cOpenRouterAI_Msg_NoImage = 'The response does not contain an image. Check that the selected model supports image generation.';
  cOpenRouterAI_Msg_UnexpectedResponse = 'Unexpected response from OpenRouter: %s';
  cOpenRouterAI_Msg_HttpError = 'OpenRouter request failed (HTTP %d): %s';
  cOpenRouterAI_Msg_NotSupported = 'The "%s" feature is not supported by the OpenRouter plugin.';
  cOpenRouterAI_Msg_ImageBadData = 'The image returned by OpenRouter cannot be decoded.';

  { Settings validation }
  cOpenRouterAI_Msg_BaseURL = 'Please enter the Base URL for OpenRouter.';
  cOpenRouterAI_Msg_InvalidURL = 'Invalid Base URL. Please provide a valid localhost, HTTP or HTTPS URL.';
  cOpenRouterAI_Msg_APIKey = 'Please enter the OpenRouter API key.';
  cOpenRouterAI_Msg_Model = 'Please enter or select a model for OpenRouter.';
  cOpenRouterAI_Msg_Timeout = 'Please enter a valid timeout in milliseconds (greater than zero).';
  cOpenRouterAI_Msg_Temperature = 'Please enter a temperature between 0 and 2, or leave the field empty.';
  cOpenRouterAI_Msg_MaxTokens = 'Please enter a valid max tokens value, or leave the field empty.';

  { Registry storage }
  cOpenRouterAI_RegKey = '\software\MarijSoftAIPlugins\OpenRouter';
  cOpenRouterAI_RegKey_Enabled = 'Enabled';
  cOpenRouterAI_RegKey_BaseURL = 'BaseURL';
  cOpenRouterAI_RegKey_Model = 'Model';
  cOpenRouterAI_RegKey_ApiKey = 'ApiKey';
  cOpenRouterAI_RegKey_Timeout = 'Timeout';
  cOpenRouterAI_RegKey_SystemPrompt = 'SystemPrompt';
  cOpenRouterAI_RegKey_Temperature = 'Temperature';
  cOpenRouterAI_RegKey_MaxTokens = 'MaxTokens';
  cOpenRouterAI_RegKey_WebSearch = 'WebSearch';
  cOpenRouterAI_RegKey_WebFetch = 'WebFetch';

implementation

end.
