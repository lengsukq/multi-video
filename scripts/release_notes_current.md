## 0.1.0-dev.38

- Unify teaching workspace tools across classroom and live presets (`TeachingPreset`, teaching core/UI modules) and establish the cross-provider live co-host baseline.
- Implement cross-platform live co-host role transitions and provider-specific credential/token switching across Dart runtime and Web provider bridges.
- Support on-demand native realtime provider activation on iOS and guard preview capture ownership across room entry and exit.
- Stabilize Agora remote frame binding and iOS camera lifecycle, isolate iOS camera frame buffers in Darwin WebRTC and video effects, and safely release provider capture resources and IVS views on teardown.
- Use scene-specific meeting and live event messages in room event overlays and resolve SDK UI release analysis diagnostics since dev.36.
- Expose front/rear camera switching in the primary live controls for hosts and publishing co-hosts, subject to provider capabilities.
- Add room-scoped RealtimeRoomTools for custom dock and rail actions, teaching and sidebar tabs, ordered built-in teaching creation controls, feature and role predicates, shared pending state and error handling; preserve default layouts and independent headless APIs.
- Show a teaching-tools action-required indicator for unanswered open quizzes and polls across classroom, meeting and live layouts; clear it only when all responses are confirmed or the activities close.
- Verification: this preview requires the repository release gates and staged package analysis/dry-run; real-device provider interoperability and redistribution/license acceptance remain separate.
