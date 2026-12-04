# The group board's mockups (V3, #6)

The approved mockups of the guild group board (V3, 2026-12-03): the visual and functional
baseline `docs/GROUPES.md` ("The UI (V3)") describes and PR C implements. Invented guildmates,
French labels.

| File | What |
|---|---|
| `GuildeV3.dc.html` | the board itself: one component whose `scenario` attribute picks the state (browsing, applying, leading, publishing, availability, full, expired, a raid, a long board...) and `language` the client's (`fr`, `en`) |
| `V3Publier.dc.html` | Publier une annonce (scenario `publish`) |
| `V3Chef.dc.html` | the leader with applicants (scenario `leader`) |
| `V3Dispo.dc.html` | Me rendre disponible (scenario `available`) |
| `V3Alertes.dc.html` | the alerts (PR D, PR E): the chat lines, the counts, the minimap |

They are design-canvas sources: they render in the artifact viewer they were made in (its
`support.js` runtime isn't part of this repo), not as plain pages. The frames the acceptance
compares against (1, 2, 9, 10, 11, 15 and 17: browsing, applying, publishing, the leader, a raid,
a long board, long texts) go beside the in-game screenshots in PR C.

A refinement pass after the first in-game look (2026-12-03, a design critique of the shipped
board) supersedes parts of V3: the rows, the application's state on its row, the headings, the
empty state, the counters and the forms. `docs/GROUPES.md` ("The UI (V3)") describes the result.
