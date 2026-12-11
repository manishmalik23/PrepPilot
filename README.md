# PrepPilot

A native macOS assistant for interview practice, coding explanations, and meeting notes. Built with SwiftUI and AppKit, with OpenRouter for AI responses and Deepgram for meeting-audio transcription.

## Features

- AI chat with streamed answers, conversational interview answers, and optional coaching feedback.
- Searchable model menus for Gemini, Claude, DeepSeek, OpenAI, and other OpenRouter providers, including a clearly labeled free tier.
- Optional automatic retry with the free router after eligible credit, timeout, rate-limit, or provider errors.
- Screenshot attachments reviewed before sending, with model image-input checks.
- System-playback transcription with a configurable silence delay and optional automatic sending.
- Independent typed drafts and meeting transcripts: typing does not require stopping listening.
- Microphone dictation, text-session export, a floating window, and a menu bar shortcut.
- Adjustable 30–100% window opacity and arrow-cursor handling in experimental shield mode.

## Requirements

- macOS 14 or later.
- The downloadable app is built for Apple Silicon (M1 or newer). The source can be compiled on an Intel Mac for that Mac's architecture.
- An OpenRouter API key. Free models still need a valid key and available free quota.
- A Deepgram API key for meeting transcription. Deepgram pricing and limits are separate.
- Apple Command Line Tools or Xcode to build from source.

No external Swift package dependencies or hosted application backend are required.

## Download and setup

Download the app-and-source ZIP from [Releases](https://github.com/manishmalik23/PrepPilot/releases), extract it, and move `PrepPilot.app` into Applications.

This is an ad-hoc-signed development build, not an Apple-notarized distribution. If macOS blocks it, follow [Apple's instructions for opening a trusted app](https://support.apple.com/en-us/102445). Do not disable Mac security globally.

Open Settings, enter your own provider API keys, choose a model, and save. Screen/system-audio, microphone, and Apple Speech Recognition permissions are requested when the corresponding feature is used.

## Build from source

```sh
git clone https://github.com/manishmalik23/PrepPilot.git
cd PrepPilot
./build.sh
open dist/PrepPilot.app
```

The script compiles a release build, runs the built-in tests, assembles the app bundle, includes the MIT license, and signs it locally. It does not notarize the app.

To choose an output path or keep build intermediates elsewhere:

```sh
PREPPILOT_BUILD_DIR=/absolute/path/to/build ./build.sh /absolute/path/PrepPilot.app
```

The built executable also accepts `--self-test`. The current test suite has 56 checks covering streaming, model catalogs, credentials, transcription assembly, fallback/cancellation, queues, and simultaneous typing/transcript state. The tests use fake keys and mocked inference; they do not spend provider credits.

## Controls

| Control | Action |
| --- | --- |
| Enter | Send when the AI is idle |
| Shift+Enter | New line |
| Option+Space | Show or hide PrepPilot |
| Command+, | Settings |
| Command+Shift+0 | Restore 100% opacity |
| Model menu | Change the model for the next response |
| Half-circle button | Window opacity slider and presets |
| Shield button | Experimental window exclusion and normal-arrow pointer policy |

Typing remains available while listening and while an answer streams. Spoken questions can auto-send independently. With Auto-send off, use **Add to my draft** to incorporate captured speech explicitly.

## Free fallback

Enabled by default and configurable in Settings. Eligible credit or availability errors retry the same question once with `openrouter/free`. Partial text is cleared before the replacement answer, and a notice and reply badge identify the fallback. Free tier stays active for the session while the saved preferred model is retained.

There is no automatic paid fallback. Authentication failures, permission/content-policy errors, invalid requests, offline errors, and cancellation are not bypassed. Free quotas can still be exhausted; paid tokens already generated before a failed request may still be billed.

## Privacy and local storage

**API keys are saved in an unencrypted local file**, with owner-only permissions (file `0600`, directory `0700`):

```text
~/Library/Application Support/local.preppilot.desktop/credentials.json
```

Keychain is not used. Do not commit, share, or attach that file. Other processes running as your macOS user may be able to read it. Repository and release packages do not include saved keys, conversations, or preferences.

Conversations and screenshots stay in memory unless you export text. Sent chat, screenshots, and configured background go to OpenRouter and its selected model providers. System playback streams to Deepgram while listening is on; this can include other apps' playback and notification sounds. Apple microphone dictation may process audio on Apple's servers. Provider data policies and usage charges apply.

## Screen-sharing limitations

Shield mode requests a legacy macOS window-exclusion flag. Modern screen-capture tools can ignore it: **full-desktop invisibility is not guaranteed**. The arrow-pointer behavior does not hide cursor movement from a receiver. Opacity is a local appearance setting and does not create capture protection.

Use selected-window sharing where appropriate, and check the receiver's actual view. The native cursor-event regression check and mixed-input UI check used an isolated QA app with simulated listening; receiving-side Teams/Meet behavior remains unverified.

## Documentation

- [Detailed usage guide](README.txt)
- [Release notes and validation limits](RELEASE-NOTES.txt)
- [OpenRouter model catalog](https://openrouter.ai/api/v1/models)
- [OpenRouter free router](https://openrouter.ai/openrouter/free)

## License

Copyright (c) 2026 Manish Malik. Released under the [MIT License](LICENSE).

### Reading while listening

Click the pin on an assistant answer to keep it in a separate scrollable reading area. Listening, automatic sending, and AI replies continue in the background. Click the filled pin or **Latest** to return to the bottom of the conversation. The new reply count includes responses still being generated. Pinning does not filter speech or change which transcripts are sent.

The default answer style is labeled **Natural Indian English** in Settings. It requests simple, conversational spoken answers without a forced accent, intentional errors, or invented experience. Add your real background to personalize answers. Model output can vary; review answers before using them.

SPEECH IGNORE PHRASES (0.10.0)
Settings includes an editable list (one phrase per line), an enable switch, and
Restore predefined phrases. Click Save settings to persist changes on this Mac.
No rebuild is needed for later edits. Empty lists remain empty.
Only entire acknowledgement-only spoken turns are skipped before automatic AI
sending, including combinations such as “hmm, okay, got it”. Questions like
“Okay, why Redis?” are sent unchanged. Manual sends and captured speech with
Auto-send off are preserved. Matching ignores case/punctuation and recognizes
common elongated filler spellings; it does not detect vocal tone or guarantee
every transcription variant. Add missed variants to your list.
Defaults include hmm/mhmm/mm, um/uh/ah/er/erm, acha/achha/accha, haan/han/ji,
ok/okay/okey, yeah/yep/yup/yes, right/alright/all right, sure/fine/cool, got it,
gotcha, I see, understood, noted, makes sense, sounds good, fair enough, correct,
exactly, absolutely, thanks/thank you, and no problem. Remove any phrase you want
to send on its own. Deepgram transcription still occurs and may be billed; the
filter prevents a subsequent AI request for skipped turns.
