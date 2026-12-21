# Connect OpenAI or Google Gemini

An **API key** is a private code that lets Transcriber use your provider account. One key is enough. The provider may charge for each request. Keep your key out of messages, screenshots and bug reports.

[Get an OpenAI key](#openai) · [Get a Google Gemini key](#google-gemini) · [Check what gets sent](#data-transfer)

## Connect a provider

1. On **Connect a provider**, select the provider that issued your key. Already set up? Go to **Settings → Providers & API keys**.
2. Paste the key into **API key** and choose **Connect**. The **?** button opens instructions for that provider.
3. Choose **Next** or open **Settings → Model selection**. Under **Speech to text**, select who receives your audio. Leave **Summary** on if you want an overview and to-dos. You can choose a different provider for summaries.

<p align="center">
  <img src="assets/connect.png" width="36%" alt="Connect a provider with the empty API key field and its help button">
  <img src="assets/models.png" width="36%" alt="Model selection with separate provider choices for Speech to text and Summary">
</p>

## OpenAI

1. Check [API billing](https://help.openai.com/en/articles/8156019). App subscriptions and API usage are billed separately.
2. Open [API keys](https://platform.openai.com/api-keys). Create a separate key for Transcriber. Allow model listing and audio transcription, plus text generation if you use summaries or AI editing.
3. [Copy the key](https://help.openai.com/en/articles/4936850-where-do-i-find-my-openai-api-key) when it appears and [connect it in Transcriber](#connect-a-provider). You may only see the full key once.

Transcriber connects directly from your device and stores the key in secure device storage. A compromised device could still expose it. Review [OpenAI’s key safety guidance](https://help.openai.com/en/articles/5112595-best-practices-for-api-key-safety) before saving a key.

## Google Gemini

Check the [Gemini API terms](https://ai.google.dev/gemini-api/terms) first. Google limits use to adults aged 18 or older for professional or business purposes. It requires paid services for API clients offered in the European Economic Area, Switzerland or the United Kingdom.

1. Open [Google AI Studio](https://aistudio.google.com/app/apikey). Select or create a project. Check its billing and usage limits.
2. Create a key for Transcriber and restrict it to the Gemini API. Google rejects unrestricted standard keys. [Google’s key setup guide](https://ai.google.dev/gemini-api/docs/api-key) explains how to update an older key.
3. Copy the key and [connect it in Transcriber](#connect-a-provider).

For unpaid services, Google may use submissions to improve products and have people review them. Keep sensitive and confidential information out of those services.

## Data transfer

| When you use… | Your chosen provider receives… |
| --- | --- |
| Recording or dictation | Audio and supported dictionary hints. Live audio goes to the provider as you record. Otherwise it is sent when you finish. |
| Import, Open with or Share | The audio and supported hints as soon as the file opens. A recovered Android selection waits for confirmation. |
| [AI editing](using-transcriber.md#choose-how-to-clean-up-speech) | Text and dictionary entries, even if summaries are off. Auto and Off skip this extra request. |
| Summary | The transcript, automatically when enabled or when you request a summary. Dictation creates no summary. |

Cancelling cannot recall data already sent. Charges and retention depend on your account. AI editing may use several requests. [Higher speeds](using-transcriber.md#choose-a-processing-speed) can cost more. Read the [privacy policy](privacy-policy-en.md) before sending private audio.

## If connection fails

| Problem | What to try |
| --- | --- |
| Key rejected | Check the provider, copy the full key again and review its permissions. |
| Model missing | Choose **Refresh models** in the picker. Check your project’s access. |
| Test passes but transcription fails | Check your connection, billing, usage limits and [file size](using-transcriber.md#import-an-audio-file). |
| Secure storage unavailable on Linux | Unlock the desktop keyring and choose **Retry**. |

## Rotate or revoke a key

Under **Settings → Providers & API keys**, open your provider. **Test** checks the saved key. While editing, use **Replace** to verify and save the new key. If that fails, the saved key stays in use. **Disconnect** removes it from this device only.

If a key may have leaked, revoke it on the provider’s site immediately. Review usage and create a replacement.
