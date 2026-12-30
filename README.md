# Papped for iPhone

> You're famous to twelve people.

Papped is a weekly magazine of you and your friends, shot by each other. You can't post yourself: other people photograph you, and you decide what gets kept.

## How it works

| Word | What it means |
| --- | --- |
| **Issue** | One edition of your magazine. It has a cover and a few stories. |
| **Story** | One item inside an issue: a big photo, a roll of film, prints or just words. |
| **Papped by** | How many *different* people have photographed you. The same friend counts once. |
| **Caught** | How many different people you've photographed. |
| **Assignment** | One brief a week, the same for everybody. Optional. |

## Run it

Needs Xcode 27 and an iPhone on iOS 26 or later.

1. Open `Papped.xcodeproj` and choose your team under Signing.
2. Pick your iPhone and press Run. After the first install it works over Wi-Fi.

There are no packages to install and no keys to add.

## Find your way around

| Folder | What's in it |
| --- | --- |
| `App` | Entry point, router and tabs |
| `Model` | What's saved, phone-to-phone delivery and the weekly assignments |
| `Features/SignUp` | Welcome, number, code and press pass |
| `Features/Home` | Feed, covers, reader and PDF export |
| `Features/Create` | Cover and story editors |
| `Features/Camera` | Shooting and developing |
| `Features/People`, `Features/Profile` | Friends, profiles, photos and settings |
| `Shared` | Paper, type, motion, posters, reporting and blocking |

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/PRODUCT.md](docs/PRODUCT.md) and [docs/LAUNCH.md](docs/LAUNCH.md).

## Not built yet

- **Accounts.** The sign-up screens are finished, but no server checks them. `Accounts.live` is `false`.
- **Friends far away.** Photos and issues move only when two phones are near each other.
- **Moderation.** Reports are stored on the phone. They need somewhere to go before launch.

## Not in git

- `Papped/Resources/Mine.xcassets`: the example photos. They show real people, so a fresh clone shows blank frames.
- `Papped/Resources/server.txt`: one line, the server's address, such as `http://my-mac.local:4870`. Without it the app works phone to phone only.
