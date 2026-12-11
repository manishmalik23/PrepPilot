PrepPilot 0.10.0 — native macOS assistant

Requires macOS 14 or later. The included app is built for Apple Silicon.
No backend server or package dependencies are required.

GET STARTED
1. Open PrepPilot.app. You can copy it into Applications using Finder.
2. Open Settings (gear icon or Command-comma).
3. Add an OpenRouter API key from https://openrouter.ai/settings/keys
   Choose a model from the dropdown. New installs default to the free router;
   existing saved choices are preserved. Screenshots require a Vision model.
   An API key needs access to that model and sufficient provider credits.
4. For meeting transcription, add a Deepgram API key from
   https://console.deepgram.com/ and select the transcription language.
   Deepgram Nova-3 usage is billed to your own account.
5. Click Save settings. Both keys are saved automatically on this Mac and reload
   after quitting or restarting. Change or clear a key in Settings and save again
   to replace or remove it. Keychain is not used. Keys are kept in an unencrypted
   local credentials.json file inside the app's Application Support folder;
   the folder is restricted to your account (0700) and the file to owner read /
   write (0600). Existing keys from old Keychain builds are not migrated or deleted.
   Enter them once in this version.

PINNED ANSWERS AND NATURAL SPOKEN STYLE (0.9.0)
Click the pin on any AI answer to keep reading it in a separate scrollable area.
New questions still go to AI and replies continue in the background. Click the
filled pin or Latest to jump back to the newest reply. The new reply count
includes replies still streaming. All messages remain in session history.
Pinning does not filter speech or change which transcripts are sent to AI.
Settings labels the default spoken style Natural Indian English: simple wording,
short sentences, and relaxed spoken phrasing without a forced accent, deliberate
grammar errors, or invented experience. Coaching and Notes remain available.

CURSOR CORRECTION AND MIXED TYPING/LISTENING (0.8.0)
The chat editor now overrides its own cursor rectangles, tracking-area events,
mouse events, and keyboard events when shield mode is on. The main window also
applies the policy directly after event handling, and a deferred app-local event
monitor covers native fields. This no longer relies solely on the optional
application subclass or global window-number hit testing. Cursor shape remains
local UI behavior; the pointer may still appear in a remote screen share.

You can type while meeting listening is active or an AI reply is streaming.
The editable draft and Meeting transcript panel are separate, so interim speech
cannot overwrite typed text. Spoken questions auto-send independently when
Auto-send is on. With Auto-send off, completed speech is held separately until
you choose Add to my draft. That button does not stop listening. Manual Send /
Enter works while listening is on, when no AI reply is already in progress.
After stopping mid-utterance, Add to my draft can include the remaining partial
transcript. Old captured text is not automatically sent when Auto-send is enabled.

ARROW CURSOR AND WINDOW OPACITY (0.7.0)
While the shield / experimental capture-exclusion toggle is ON, PrepPilot keeps
an arrow pointer over its own windows instead of switching to a text I-beam.
It also prevents the normal hide-until-mouse-move behavior during typing over
its windows. Turning shield OFF restores normal cursor rectangles. The policy
uses only app-local events; it does not monitor, move, hide, or suppress the
pointer globally, and it does not change another app's cursor behavior.

This does not hide your pointer from Teams/Meet. Screen sharing may still show
pointer movement, and the experimental window exclusion itself may be ignored.

Click the half-filled-circle icon in the header to change Window opacity, or
use the same controls in Settings. The slider spans 30–100%, with 30/50/75/100%
presets. Changes apply immediately and are remembered between launches. The
assistant window changes opacity; Settings stays opaque for readability.
Use Command-Shift-0, or PrepPilot → Reset Window Opacity, to restore 100%.

AUTOMATIC FREE-TIER FALLBACK (0.6.0)
Settings → Automatically fall back to free tier is ON by default and saved
across launches. If a selected model fails with credits/spending limit (402),
missing model (404), timeout (408), rate limit (429), or provider/server error
(5xx), PrepPilot retries the same question ONCE with openrouter/free. Transport
timeouts and interrupted connections can also qualify. There is no paid fallback.

A visible notice identifies the retry and the answer is labeled Free fallback.
Any partial paid answer is cleared before the free answer restarts. History,
images, background, mode, and answer style are retained in the retried request.
Already generated paid tokens may still be billed by the provider.

Free tier remains selected for the rest of the current app session so queued
meeting questions continue on free models. Your previously saved preferred
model remains unchanged; select another model to switch back. Saving Settings
while free tier is selected explicitly makes it your saved preference.

Authentication errors (401), permission/content-policy failures (403), invalid
requests, offline errors, and user cancellations do not trigger fallback. An
already-selected free router is not retried again. If the free retry fails,
the app shows the failure and pauses auto-send, preserving later queued turns.
Stop cancels both the selected-model attempt and any in-progress free retry.

Free-tier availability and quotas still apply, and a valid OpenRouter key is
required. This feature cannot bypass failed authentication or fix a lack of
internet connectivity. The earlier Clerk authentication error still requires
a valid OpenRouter credential.

MODEL DROPDOWN AND FREE TIER (0.5.0)
Use the model dropdown above the conversation to switch models immediately, or
choose one in Settings and save. One model answers each request. Changing the
model does not run multiple models simultaneously or change an active request.

Groups: Free tier, Gemini, Claude, DeepSeek, OpenAI, and Other providers.
Labels show Free or Paid / credits. Vision means the model accepts image input.
Settings includes search and a Custom model ID option. Refresh reloads the
public OpenRouter model catalog, without sending any keys or conversation data.
Only text-output chat models are listed; batch, embedding, and image/audio
output models are excluded. List updates do not overwrite the selected model.

The Free tier group includes “Free models — automatic selection” (openrouter/free)
and currently listed zero-priced text models. A valid OpenRouter API key is
still required. Free availability/rate limits are controlled by OpenRouter.
There is no automatic fallback from a selected free model to a paid model.
Paid Claude, Gemini, or DeepSeek models are not presented as free merely because
their vendor offers a separate consumer plan. Deepgram audio is billed separately.
Models with explicit request/image-input charges are not labeled Free.

The latest public catalog is cached for use when refresh fails. The free router
remains available even before the first catalog load. Provider groups populate
when a live or cached catalog is available. Old/custom saved IDs are preserved;
they may no longer be available at the provider.

If a conversation contains screenshots, use a Vision model, or start a new
text-only session before choosing a text-only model. Current capability metadata
is used for this check; unknown custom IDs are left to the provider to validate.

References:
https://openrouter.ai/api/v1/models
https://openrouter.ai/openrouter/free

CONVERSATIONAL INTERVIEW ANSWERS
The default answer style is Spoken interview answer. Replies are prompted as
concise first-person answers you could say aloud, using natural contractions
and short paragraphs instead of coaching preambles or essay-style formatting.
Choose Coaching feedback in Settings if you prefer guidance and critique.
The preference is saved on this Mac. Notes mode retains its summary format;
Coding mode still includes code and complexity when appropriate.

Add your real background in Settings for personalized answers. The instructions
prohibit invented work history or achievements, and ask for real details when a
past-experience answer needs them. Hypothetical questions should stay hypothetical.
Language models can still invent details: review any personal claims before use.
Replies are displayed as text; this update does not add spoken audio playback.

MEETING AUDIO AND AUTOMATIC ANSWERS
- Play the meeting through your Mac. PrepPilot captures system playback, not
  the meeting microphone. Headphones help keep your own voice separate.
- Choose the pause length (1–10 seconds in half-second increments; default 2).
  Stop listening before changing the pause length or transcription language.
- Click Listen to meeting. Allow Screen & System Audio Recording in macOS
  System Settings → Privacy & Security. Reopen the app if macOS requests it.
- System audio streams directly to Deepgram while listening is on. This includes
  other apps' playback and notification sounds; it is not isolated to Teams.
- The recognized text appears in a separate Meeting transcript panel. Your typed
  draft stays editable while listening continues. With Auto-send ON (the default),
  a finalized utterance is sent after Deepgram detects the selected silence gap.
  Recognition and network latency can add to the selected pause duration.
- The AI answer streams into the conversation. Later questions queue while the
  current answer is being generated, then send in order. A provider error turns
  Auto-send off and preserves later queued turns for review.
- With Auto-send OFF, speech accumulates in the transcript panel. Use Add to my
  draft when you want to edit/send it. Listening does not need to stop.
- You can review queued text whenever the AI is idle, while listening continues.
- Listening does not start automatically when the app opens. The red indicator
  means capture is active. You can stop it from the window or menu bar.

OTHER CONTROLS
- Option-Space: hide or show the assistant. If another app owns this shortcut,
  use the PrepPilot menu bar icon instead.
- Eye-slash: hide the whole app immediately, including settings sheets. This
  releases text-field focus, resets PrepPilot's cursor to the arrow, and returns
  keyboard focus to the previous app. Meeting listening remains running.
  Command-H, Option-Space while active, and the menu bar Hide action use the
  same path. When you show PrepPilot again, click its message box before typing.
- Pin: keep the window above ordinary windows.
- Screenshot: choose a display. Review the attachment before sending it to AI.
  PrepPilot temporarily hides its own window while taking the screenshot.
- Dictate: manually capture YOUR microphone using Apple Speech Recognition.
  Stop, then Add to message. Microphone and Speech Recognition permissions are
  requested separately. Dictation is separate from Deepgram system audio.
- Enter or Command-Enter: send. Shift-Enter adds a new line.
  Enter confirms active input-method composition before it sends a message.
- Stop: cancel an AI reply. Partial replies can remain in conversation history.
- Ellipsis menu: export a text transcript or clear the in-memory session.
- Closing the window stops listening and cancels the current AI request. The
  menu bar app remains available. Quit with Command-Q to end the process.

EXPERIMENTAL CAPTURE EXCLUSION (0.2.0)
Click the shield icon in the header, or enable Experimental capture exclusion
in Settings. This requests NSWindow.sharingType = .none for PrepPilot windows
and new sheets. An orange banner means REQUESTED, UNVERIFIED. It does not mean
that sharing exclusion is enforced. Turn it off to restore original window
sharing flags. The option starts off every time the app launches.

This uses the legacy macOS flag. Apple documents that this is no longer a
reliable exclusion mechanism; ScreenCaptureKit can ignore it. The implementation
is identical for Teams and Google Meet because macOS exposes no per-meeting-app
exclusion enforcement API to PrepPilot. No changes are made to Teams, Chrome,
Meet, screen-sharing settings, or macOS privacy/security controls.

Use FULL-SCREEN-SHARE-TEST.txt to compare ON and OFF from a receiving device.
No API keys, audio capture, or AI calls are required to test window visibility.

MICROSOFT TEAMS / GOOGLE MEET AND SCREEN SHARING
In Teams choose Share → Window (or the native macOS window picker), then select
only the application window you intend to present. PrepPilot is a separate app.
Test the viewer's result before relying on this workflow.

There is NO guaranteed invisible/undetectable mode for full-desktop sharing.
Modern capture tools may capture any visible PrepPilot window. Hiding a window
hides it locally too. macOS recording indicators are not suppressed. No process
masquerading or unsupported capture-bypass implementation is included. The
experimental legacy exclusion request above may be ignored by modern capture.
Microsoft: https://support.microsoft.com/en-us/teams/meetings/present-content-in-microsoft-teams-meetings
Apple: https://developer.apple.com/documentation/appkit/nswindow/sharingtype-swift.enum/none

DATA AND STORAGE
API keys: unencrypted local file at
~/Library/Application Support/local.preppilot.desktop/credentials.json
Folder permissions: 0700. File permissions: 0600. The file reloads automatically
on launch. Keys are not stored in the app bundle or UserDefaults, never included
in exported transcripts, and never logged by the app. A copied or backed-up
credentials file contains the keys; any process running as your macOS user can
potentially read it. No Keychain APIs are used. Old Keychain items are untouched.
Model, background, language, pause, auto-send preference: local UserDefaults.
Chat and screenshots: process memory only, unless you explicitly export a text
transcript (which does not contain image files). A failed request may still have
reached the provider. Content sent to OpenRouter/model providers and audio sent
to Deepgram are subject to their own retention and account policies.
Dictation may process microphone audio on Apple's servers. Auto-send forwards
recognized system-audio text to OpenRouter while enabled. The app has no
analytics or hosted backend. It does not initiate calls or join meetings.

BUILD FROM SOURCE
Install Apple's Command Line Tools (xcode-select --install), then in this folder:
  ./build.sh
Optional external build folder:
  PREPPILOT_BUILD_DIR=/absolute/path/to/build ./build.sh /absolute/path/PrepPilot.app
The build compiles for the current Mac architecture. An Intel Mac can build an
Intel app from the same source. The script runs the built-in self-tests and signs
locally (ad hoc). It does not notarize or produce an App Store release.

TESTING LIMITS
Compilation, protocol/state tests, packaging, and a local launch can be checked
without provider credentials. Real transcription and AI answers need your keys
and macOS permissions. No live Teams meeting or full-screen invisibility claim
has been verified. This is a first working development build, not a notarized
commercial release.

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
