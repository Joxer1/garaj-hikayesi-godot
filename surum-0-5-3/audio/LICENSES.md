# Ses dosyaları / Audio provenance

The following files are bundled locally so the running game does not contact any asset provider. All source recordings are under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/), allowing commercial use, adaptation and redistribution; attribution is included for traceability.

| Local file | Source and contributor |
|---|---|
| UI/button.wav | [Button Press](https://freesound.org/people/riel26/sounds/752012/) — riel26; recorded mechanical keyboard switch |
| Settings/dial.wav, UI/blocked.wav | [Push Toggle Switch 1](https://freesound.org/people/cookies%2Bpolicy/sounds/556630/) — cookies+policy; two distinct transients from a mechanical latching switch |
| UI/detent.wav | [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds) — Kenney; `tick_001.ogg` |
| UI/confirm.wav | [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds) — Kenney; `select_002.ogg` |
| Menu/handle.wav | [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds) — Kenney; `open_001.ogg` |
| Menu/latch.wav | [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds) — Kenney; `close_001.ogg` |
| Multiplayer/check-in.wav | [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds) — Kenney; `drop_001.ogg` |

Portions were trimmed, filtered, peak-limited, and converted to compact mono PCM WAV. The Freesound assets were obtained through their publicly served high-quality preview; Kenney files were obtained through the [CC0 Sounds mirror](https://cc0-sounds.exi.software/download/kenney_interfacesounds/). [Kenney UI Audio](https://kenney.nl/assets/ui-audio) was considered as a separate CC0 sound bank; none of its samples were imported. No assets from [Sonniss](https://sonniss.com/gdc-bundle-license/) or [Pixabay](https://pixabay.com/service/license-summary/) are copied into the public source tree because their no-standalone-redistribution terms make them a poor fit for loose WAV files.

Vehicle, environment, NPC, and music categories are separate mixer buses. Add only independently verified assets to them as those gameplay systems gain audio sources.
