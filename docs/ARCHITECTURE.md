# Architecture

SwiftUI, iOS 26, no third-party code.

## Shape

- `Store` is the single source of truth. It saves one JSON file, plus one JPEG per photo. New saved fields are always optional, so an older save still opens. A save that can't be read is copied aside, never overwritten.
- `Router` holds the selected tab, one navigation path per tab, and anything covering the whole screen (camera, darkroom, "It's out").
- `Page { content } glass: { controls }` is the layering rule. Anything you'd hold is paper and gets the texture. Anything you press or look through is Liquid Glass and sits above it.

## Keys

`Identity` holds two keys made on the phone and kept in its Keychain: one signs, one opens. The public halves are a friend's `card`, and their id is a hash of it, so nobody can claim an id without the keys behind it. A copy is kept in the person's own iCloud Keychain, so a new iPhone brings it back. We never have it.

## Moving things between phones

`Nearby` finds phones with MultipeerConnectivity. `Line` proves who is on the other end and encrypts everything after that. `Nearby` knows nothing about photos: it asks its `Desk`, which is `Store` (see `Delivery.swift`).

1. Things wait in `Store.data.mail` as `Letter`s: a photo you took of somebody, a photo of you that you kept, a circle, an article.
2. A friend in range gets theirs directly. A letter is removed only once the other phone confirms.
3. For friends who aren't there, each letter is sealed into a `Parcel` that only they can open and offered to friends who know them. Which friends you share is compared without naming them.
4. The carrier hands it over and brings back a signed receipt. Parcels are thrown away after three weeks, 80 at most.

Received data is checked before it's saved: size, image dimensions, counts, repeats, and whether the sender is a friend and not blocked. Names always come from your own friends list, never from the message.

## The server

`Server` signs requests and `Online` runs the rounds. It empties the same `mail` queue as `Nearby`, with the same sealed `Parcel`s, so the server passes things along without opening them. With no address in `Info.plist`, none of this runs.

- A photo is locked once and stored once. Each friend is sent the key to it, not another copy.
- Chats are kept, still locked, for 30 days after delivery so a new phone can catch up.
- The backup is locked with a key made from the one in iCloud Keychain. Undeveloped film isn't in it.
- Each parcel is sealed with a fresh key, but to the friend's one lasting key. Somebody who stole that key could open old parcels they had also copied. Changing keys per message is still to do.

## Who somebody is

`FaceCheck` runs on the phone with ARKit: random movements, and enough depth that a photo or screen is refused. The app reports that it passed, and the server can't confirm that yet, so a tampered app could lie. App Attest closes that gap and needs a paid developer account.

We don't match gallery photos to a face. Apple's general image comparison was measured on our own photos and it scored different people as alike as the same person. So the live photo is the proof, and friends name friends by hand.

## The widget

The app copies up to six small photos of friends to a folder it shares with the widget (`WidgetShelf`). Examples are used only until a real one arrives.

## Memory

There's no limit on photos, so nothing small may load a full-size image. `Photo` uses `Store.thumb` below 230 points wide. The darkroom takes 36 frames at a time.

## Tests

- `Rehearsal.swift` runs three people's `Store`s against each other: carrying, receipts, posting, names, comments, chat, circling, articles, limits and old saves. `-testshots -tour <screens>` runs it and pictures each screen.
- `PappedUITests/Flow.swift` taps through the app. It needs a paid developer account or a free app slot on the phone.

Both work in debug builds only, in a temporary folder.
