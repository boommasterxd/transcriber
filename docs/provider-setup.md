# Provider Key Setup

Transcriber uses personal provider credentials. A ChatGPT or Gemini consumer subscription is not the same as API access, and provider billing is independent.

On first launch, expand a provider on **Connect a provider**. Later, open **Settings → Providers & API keys**. One key per provider covers all the tasks you assign to it. Connect both providers only if you want to use both.

## OpenAI

Transcriber makes direct API requests from the Android app with your personal OpenAI key. OpenAI recommends keeping keys on a backend because a compromised client can expose the key and allow charges or account access under your credentials. If you choose to connect OpenAI, use a dedicated project key with the narrowest available permissions and set spending controls before connecting it. See [OpenAI's API key safety guidance](https://help.openai.com/en/articles/5112595-best-practices-for-api-key-safety).

1. Sign in to the [OpenAI Platform](https://platform.openai.com/).
2. Review API billing and set an appropriate project budget or usage limit.
3. Open [API keys](https://platform.openai.com/api-keys).
4. Create a secret project key with the minimum permissions available for model listing, transcription, and summary requests.
5. Copy the secret immediately. OpenAI may not display it again.
6. In Transcriber, expand **OpenAI**, paste the key and tap **Connect**.
7. Tap **Next** during setup, or open **Settings → Model selection** later. [Choose which tasks use this provider](using-transcriber.md#choose-what-gets-sent).

OpenAI API usage and ChatGPT subscriptions are billed separately. Never send the key through chat, email, screenshots, logs, or issue reports.

See the [OpenAI API quickstart](https://developers.openai.com/api/docs/quickstart) and [`gpt-transcribe` documentation](https://developers.openai.com/api/docs/models/gpt-transcribe).

## Google Gemini

Google limits Gemini API use to people aged 18 or older and to professional or business purposes. For API clients offered in the EEA, Switzerland or the United Kingdom, Google requires Paid Services. For Gemini API usage, connect a Google Cloud project with active Cloud Billing. See the [Gemini API terms](https://aistudio.google.com/docs/terms).

1. Open [Google AI Studio API keys](https://aistudio.google.com/app/apikey).
2. Select or create the Google Cloud project that should own usage and billing.
3. Create a Gemini API key. AI Studio creates an authorization key restricted to the Gemini API by default.
4. Review project quotas and billing, then copy the key.
5. In Transcriber, expand **Google Gemini**, paste the key and tap **Connect**.
6. Tap **Next** during setup, or open **Settings → Model selection** later. [Choose which tasks use this provider](using-transcriber.md#choose-what-gets-sent).

Gemini API rejects unrestricted standard keys. For a standard key used only with Gemini, find the key in AI Studio and choose **Add restrictions**, then **Restrict to Gemini API only**. If other services use the same key, create a separate authorization key for Transcriber. Use **Replace** in Transcriber and confirm the new key works. See [Google's key restriction instructions](https://aistudio.google.com/docs/api-key#secure-unrestricted-keys).

Official references: [Gemini API keys](https://ai.google.dev/gemini-api/docs/api-key), [Gemini libraries](https://ai.google.dev/gemini-api/docs/libraries), and [Gemini transcription](https://ai.google.dev/gemini-api/docs/transcribe).

## Rotate or revoke a key

Under **Settings → Providers & API keys**, use **Test** to recheck a key or **Replace** to validate a new one before overwriting it. **Disconnect** removes the locally stored key. To invalidate it for API requests, revoke it in the provider's key console. If you think someone has obtained your key, revoke it immediately and review your provider usage. For regular rotation, connect and test a replacement before revoking the previous key.

## Data Transfer

Open **Settings → Model selection** to check which provider handles each step. Each request uses the key for the provider on that row.

| Task | What the provider receives | When |
| --- | --- | --- |
| Speech to text | Audio and, on supported models, dictionary hints | When you tap **Transcribe**, select a file, open audio or share it to Transcriber. A recovered file selection requires confirmation. |
| Keyboard or pill | Audio and supported dictionary hints, using the speech-to-text provider | Live as you speak or after recording ends, as shown in [dictation settings](using-transcriber.md#dictate-into-another-app). |
| Advanced text cleanup | Recognized text and dictionary entries | Before summarization or insertion, potentially in several requests during live dictation. |
| Summary | Transcript text | Automatically when enabled for a recording or file, or when you request a summary for a note. Dictation never generates a summary. |

Choosing **Advanced** for either input group enables the [cleanup model picker](using-transcriber.md#choose-how-to-clean-up-speech). You can use another connected provider even if summaries are off. Provider retention and charges depend on your account. Check [processing speed](using-transcriber.md#choose-a-processing-speed) before choosing a paid option.
