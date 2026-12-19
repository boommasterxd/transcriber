# Connect OpenAI or Google Gemini

[Get started](../README.md#get-started) · [OpenAI](#openai) · [Google Gemini](#google-gemini) · [What gets sent](#data-transfer) · [Key problems](#if-connection-fails)

Transcriber sends speech to an online service to turn it into text. An **API key** is a private code that lets the app make requests on your account. **One key is enough.** Connect a second provider only if you want to split tasks between them.

Check your provider’s API pricing and usage limits before you start. API usage can cost money separately from a ChatGPT or Gemini subscription. Keep keys out of messages, screenshots, recordings, logs and issue reports.

## Connect a provider

1. Get a key from [OpenAI](#openai) or [Google Gemini](#google-gemini).
2. On the first screen, expand your provider. If you have already finished setup, go to **Settings → Providers & API keys**. The **?** in the field opens instructions for that provider.
3. Paste your key into **API key** and choose **Connect**. The app stores the key in secure device storage and sends it with requests to that provider.
4. Choose **Next** during setup or open **Settings → Model selection** later. Pick **Speech to text** for audio. Leave **Summary** on if you want a short overview, key points and tasks. Choose a provider for it or turn it off.

<p align="center">
  <img src="assets/connect.png" width="35%" alt="Connect a provider with Google Gemini expanded and an empty API key field">
  <img src="assets/models.png" width="35%" alt="Speech to text and Summary settings after connecting a provider">
</p>

## OpenAI

1. Sign in to the [OpenAI Platform](https://platform.openai.com/). Check [API billing](https://help.openai.com/en/articles/8156019) and set an appropriate project budget.
2. Open [API keys](https://platform.openai.com/api-keys). Create a separate key for this project. Allow only the operations you need, including listing models and transcribing audio. Allow text generation if you use summaries or AI editing.
3. Copy the secret when it appears. You may only see it once. Return to Transcriber and [connect OpenAI](#connect-a-provider).

Transcriber contacts OpenAI directly from your device. Someone with access to a compromised device could use your key and run up charges. OpenAI recommends keeping keys on a server. Review [OpenAI’s key safety guidance](https://help.openai.com/en/articles/5112595-best-practices-for-api-key-safety) before deciding whether to save a personal key here.

## Google Gemini

Check the [Gemini API terms](https://aistudio.google.com/docs/terms) before connecting. Google limits use to adults aged 18 or older for professional or business purposes. Google requires paid services for API clients offered in the European Economic Area, Switzerland or the United Kingdom. Use a project with active Cloud Billing where required. A successful key test does not check these conditions.

For unpaid services, Google may use inputs and responses to improve products and have people review them. Keep personal, confidential and sensitive content out of those services. The Gemini **?** menu and the [privacy policy](privacy-policy-en.md) explain this before you connect.

1. Sign in to [Google AI Studio](https://aistudio.google.com/app/apikey). Select or create the project that should own usage and billing.
2. Check billing and quotas for that project. Create a dedicated Gemini API key restricted to the Gemini API.
3. Copy the key, return to Transcriber and [connect Google Gemini](#connect-a-provider).

Google rejects unrestricted standard keys. If you have an older key used only with Gemini, choose **Add restrictions → Restrict to Gemini API only** in AI Studio. If other services use it, create a separate authorization key for Transcriber. See [Google’s key setup instructions](https://ai.google.dev/gemini-api/docs/api-key).

## If connection fails

| What you see | What to try |
| --- | --- |
| The key is rejected | Check that the key belongs to the provider you opened. Copy the entire key again. Review project permissions and any key restrictions. |
| The key works but a model is missing | Choose **Refresh models** in the model picker. Check that your project has access to that model. |
| A request fails after a successful test | Check the network, billing, quotas and [file limits](configuration.md#audio-formats-and-limits). The test cannot guarantee a particular request will succeed. |
| Linux cannot open secure storage | Unlock the desktop keyring and choose **Retry**. See [Linux setup](desktop.md#linux). |

## Rotate or revoke a key

Under **Settings → Providers & API keys**, choose your provider.

- **Test** checks the stored key. A green checkmark and **Test successful** briefly replace the button text. An error appears below the field.
- **Replace** checks the new key before overwriting the old one. For a routine change, test the replacement before revoking the old key.
- **Disconnect** removes the saved key from this device. To stop the key working elsewhere, revoke it in your provider’s console. If someone may have copied it, revoke it immediately and review usage on the provider’s site.

## Data transfer

Review **Settings → Model selection** and **Settings → Cleanup & dictionary → Text cleanup**. The provider on each row receives that task. For example, if you use Gemini for speech and OpenAI for summaries, Gemini gets the audio and OpenAI gets the transcript.

[Text cleanup](using-transcriber.md#choose-how-to-clean-up-speech) defaults to **Auto**. Supported speech models can apply spoken corrections while transcribing. Neither **Auto** nor **Off** sends a separate editing request. Your speech provider still receives the audio and supported dictionary hints.

If you choose [Structured or Markdown](using-transcriber.md#format-transcripts-and-dictation), a compatible speech or editing model receives the formatting instructions in the same request. Trying the example in settings uses no provider.

| Task | What goes to the provider | When |
| --- | --- | --- |
| Speech to text | Audio and supported dictionary hints | [Live as you record](using-transcriber.md#transcribe-during-recording) on compatible new setups, on completion for remaining audio, or when you select, share or open a file. A recovered picker selection waits for confirmation. |
| Dictation | Audio and supported dictionary hints | [While speaking or after you stop](using-transcriber.md#what-changes-while-i-speak), using the speech provider. |
| AI editing | Recognized text and dictionary entries | A separate model checks the text before summarizing or inserting it. This can take several requests, even with summaries off. |
| Summary | Transcript text | Automatically for notes when enabled, or when you ask for a summary. Dictation never creates a summary. |

Using a separate [editing model](using-transcriber.md#choose-how-to-clean-up-speech) or a paid [processing speed](using-transcriber.md#choose-a-processing-speed) can increase costs. Retention and charges depend on your provider and account. Before opening private audio, check the [privacy policy](privacy-policy-en.md) and your provider’s terms.
