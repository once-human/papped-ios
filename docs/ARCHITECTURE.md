# Architecture

SwiftUI, iOS 26, no third-party code.

## Shape

- `Store` is the single source of truth. It saves one JSON file, plus one JPEG per photo. New saved fields are always optional, so an older save still opens. A save that can't be read is copied aside, never overwritten.
- `Router` holds the selected tab, one navigation path per tab, and anything covering the whole screen (camera, darkroom, "Issue 3 is out").
- `Page { content } glass: { controls }` is the layering rule. Anything you'd hold is paper and gets the texture. Anything you press or look through is Liquid Glass and sits above it.

## Moving things between phones

`Nearby` uses MultipeerConnectivity with encryption required.

1. Both people open People. One taps Add, the other accepts.
2. Photos, issues and replies wait in `Store.data.mail` as `Letter`s.
3. When a friend is in range they're sent, and removed only after the other phone confirms.

Received data is checked before it's saved: size limits, image dimensions, counts, and whether the sender is a friend and not blocked.

## No server

Papped doesn't run one and doesn't need one. The app holds everything it needs, and phones pass things straight to each other. `Letter` is a delivery queue, so any other way of carrying things, such as a person's own iCloud, would be a second way to empty it. Keep the phone-to-phone path: it proves two people met.

## Memory

There's no limit on photos, so nothing small may load a full-size image. `Photo` uses `Store.thumb` below 230 points wide. The darkroom takes 36 frames at a time.

## Tests

`PappedUITests/Flow.swift` taps through sign-up, covers, tabs and a 14-frame roll on a real phone. `-testshots -go <screen>` opens one screen with stand-in photos in a temporary folder. Both work in debug builds only.
