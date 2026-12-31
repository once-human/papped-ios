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

1. Things wait in `Store.data.mail` as `Letter`s: a photo you took of somebody, a photo of you that you kept, a comment or reaction, a note, an article.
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

`FaceCheck` runs on the phone with ARKit. `FaceQuiz` asks for six things in a random order: a turn, another head movement, two expressions, the screen's coloured lights, and a turn with an expression at the same time. It learns the resting face first, wants a rest between movements, and starts again on a jump, on the wrong turns, on a second face, or on a face with no depth. `Lamp` looks for the screen's colours on the skin. Where they can't be seen, in sunlight, one more movement is asked instead. The photo and the moving picture come from the same unbroken look. The photo stays on this phone, outside the backup, and is only used to check new pictures. `FilmClock` does the counting and has its own tests. The app reports that it passed, and the server can't confirm that yet, so a tampered app could lie. App Attest closes that gap and needs a paid developer account.

`FaceMatch` compares faces on the phone with SFace (OpenCV Zoo, Apache 2.0), converted to Core ML in half precision. It does two jobs. A new profile picture has to be the person from the face check. And in a post it can suggest a friend's name, only for friends who turned that on, and only as a question. On 52 faces from our own photos, three photos of one person found them 96% of the time at the 0.45 used here, with 6 wrong matches in 10,000. That's one person's photos, so measure again with more people before launch. Two things were tried first and were too weak: Apple's general image comparison, and a matcher we wrote ourselves without training.

`Flip` is the moving picture: thirty frames on one sheet, cut out with a paper edge, between about 600 KB and 1.1 MB. Friends get it when it changes. After moving to a new iPhone, the app asks friends' phones to send theirs again.

## The widget

The app copies up to six small photos of friends to a folder it shares with the widget (`WidgetShelf`). Examples are used only until a real one arrives.

## Memory

There's no limit on photos, so nothing small may load a full-size image. `Photo` uses `Store.thumb` below 230 points wide. The darkroom takes 36 frames at a time.

## Tests

- `Rehearsal.swift` runs three people's `Store`s against each other: carrying, receipts, posting, names, comments, chat, circling, articles, limits and old saves. `-testshots -tour <screens>` runs it and pictures each screen.
- `PappedUITests/Flow.swift` taps through the app. It needs a paid developer account or a free app slot on the phone.

Both work in debug builds only, in a temporary folder.

## What the phone works out

`Model/Smart.swift` and `Features/Nights/Eye.swift` run on the phone and send nothing.

- **Closeness.** Messages both ways, comments, reactions and photos of each other, each worth half as much after two weeks. It orders lists of friends, suggests names, and can move a friend's post up the feed by at most three hours. Nobody can see it.
- **The good ones.** Photos are split into nights wherever there's a four-hour gap. Each gets a score from Vision (how good it looks, how the worst face came out), and one is kept from each moment.
- **Search.** Names, words, dates, and what Vision sees in the photo.
- **You might know.** People who turn up in your friends' photos and comments. A friend introduces you.
