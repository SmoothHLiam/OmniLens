# OmniLens design direction

- **Subject and audience:** one person's Mac, running small AI tools ("lenses") on yay's local brains. Only OmniLens can say: everything here runs on this Mac, and it tells you exactly what leaves it.
- **Colour:** native macOS surfaces (light and dark follow the system). One accent: amber `#E0B04A`, the same accent Triangulum uses, so the host and its first lens read as one family. Green and orange only for the yay check's found / missing states, and orange for anything else that needs fixing.
- **Type:** SF Pro throughout, because this is a native Mac app; the OmniLens wordmark alone uses SF Pro Rounded so the name has a little character without fighting the system.
- **Layout:** sidebar (Home, then each lens). The homepage gives the most room to the lens list; the yay check sits above it because nothing works without yay.
- **Tone:** plain and exact. Say what a thing does and what it sends where.
- **Motion:** none, except the progress spinner while checking for yay or starting a lens.

Values live in `Sources/OmniLens/Theme.swift`.
