# StreamTestStudy

## Architecture:

StreamSessionController: actor, the archistrator of camera lifetime, preview, publishing, reconnect and end of streaming.

StreamSessionStateMachine: pure domain state machine handling permissions, errors, backgrounding, and states such as idle, previewing, connecting, and online.

Infrastructure hides HaishinKit behind the StreamingEngine protocol and handles the camera, audio, H.264/AAC encoding, RTMP, metrics, and preview.


## Lifecycle strategy:

Camera and streaming components are initialized after explicit user action.

When the application enters the background, camera preview and streaming are
stopped. Returning to the foreground does not resume them automatically; the
user starts them again explicitly.

Silent AAC fallback is used when the microphone is denied or unavailable.


## Stream parameter synchronization

Before starting a stream, the application validates the configured resolution,
bitrate, codec, and orientation against the device and streaming SDK.

The actual outgoing resolution, bitrate, and orientation must be verified
against the streaming SDK or service to confirm that they match the configured
values.


## Orientation strategy

The application supports portrait and landscape orientations. Local preview and
outgoing video use the same orientation. When the active stream cannot accept
new dimensions, the video stream is reconfigured through a controlled reconnect.
