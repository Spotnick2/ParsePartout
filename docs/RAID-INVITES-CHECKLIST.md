# Invitations de raid : à vérifier en jeu / Raid invites: what to check in game

*Pour les meneurs et les raiders qui essaient la 1.5.0. Un point qui ne marche pas : un
[rapport de bogue](https://github.com/Spotnick2/ParsePartout/issues), avec ce que dit
`/pp erreurs`. English below.*

`/console scriptErrors 1` d'abord, pour voir les erreurs Lua.

## Un meneur (un rang de la direction)

1. **L'onglet.** La fenêtre Social (touche O) a un onglet Parse Partout sous ceux de Blizzard ;
   `/pp meneur` l'ouvre aussi. Il se ferme avec un onglet de Blizzard, Échap ou la croix.
2. **Le core.** Celui de votre note, sinon le menu en haut à droite ; « N membres », **En ligne**
   puis **Hors ligne** (les deux se replient, et le restent après un `/reload`). Les mains en
   ligne sont cochés, un alt ne l'est pas et dit « Avertir seulement » (son info-bulle explique).
3. **Cocher.** Un clic sur une ligne la coche ; **Tout sélectionner** (un tiret quand une partie
   est cochée) ; en haut à droite, « 3 sélectionné(s) · 1 rappel ».
4. **Un départ.** **Lancer les invitations** : la ligne en guilde, les chuchotements, le compte à
   rebours, les invitations, le passage en raid si le groupe est plein. Chaque ligne dit ce qui
   arrive (Invité, Dans le groupe, Refusé ou expiré, Pas de réponse).
5. **Annuler, puis le reste.** **Annuler** pendant les avertissements, puis **Inviter les
   restants** : seulement ceux qui n'ont pas été invités.
6. **Un alt.** Un membre sur un alt reçoit le rappel, se connecte sur son main et vous chuchote
   **inv** : il est invité aussitôt.
7. **Réinviter.** Sur une ligne refusée ou sans réponse.
8. **Une seule personne.** Au survol d'une ligne, **Inviter** : une invitation, sans annonce.
9. **Le combat** met les avertissements en pause, la fin du combat les reprend.
10. **Les options.** Options > Parse Partout > **Invitations de raid** : le délai, la ligne de
    guilde, les chuchotements, le rappel aux alts ; tout grisé quand l'option principale est
    décochée, et l'onglet disparaît.

## Un raider (rang Raider, une équipe dans sa note)

1. Son core, sans cases ; **Inviter** sur chaque ligne, **Tout inviter (N)** en bas (son
   info-bulle dit qu'il n'y a ni annonce ni chuchotement).
2. **Tout inviter** seul ou chef de groupe : les mains en ligne invités, rien en guilde.
3. **Un membre sur un alt** : le bouton dit **Inviter les principaux (N)** et ne compte pas
   l'alt ; son **Inviter** sur sa ligne l'invite.
4. **Assistant d'un raid mené par quelqu'un d'autre** : toujours **Inviter**.
5. **Dans le groupe de quelqu'un d'autre** (pas assistant d'un raid) : **Suggérer** sur chaque
   ligne, pas de bouton en bas, et le chef du groupe reçoit la suggestion. Un meneur dans ce cas
   voit la même chose.

## Cas particuliers (à faire avec un ou deux membres prêts à aider)

Avant les cas 1 et 2, **la personne invitée coupe tout addon qui accepte les invitations tout
seul** (par exemple l'acceptation automatique des invitations de guilde d'un autre addon) : sinon
elle rejoint le groupe sans jamais refuser ni laisser expirer.

1. **Un refus.** Elle refuse l'invitation : sa ligne dit **Refusé ou expiré** en quelques
   secondes, et **Réinviter** une fois le départ terminé.
2. **Une invitation laissée sans réponse.** Elle ne touche à rien : environ une minute plus
   tard, sa ligne dit **Refusé ou expiré** (le jeu dit la même chose pour les deux).
3. **Acceptée toute seule.** Avec un addon qui accepte les invitations de guilde : la ligne passe
   à **Dans le groupe** pendant que le départ continue pour les autres.
4. **Déjà dans un autre groupe.** Elle est dans un groupe qui n'est pas le vôtre : sa ligne dit
   **Déjà dans un groupe**. Une fois le départ terminé (et environ une minute plus tard, le temps
   que l'invitation expire), **Réinviter** pour quand elle l'aura quitté.
5. **Déconnectée avant son tour.** Cochée, elle se déconnecte juste après **Lancer les
   invitations**, avant son chuchotement ou son invitation. Attendu : pas d'erreur Lua. Notez
   dans votre retour ce que dit sa ligne **pendant** le départ (par exemple **Pas prévenu**,
   **Erreur d'invitation**) et **à la fin** (par exemple **Pas invité**, **Pas de réponse**) :
   ce cas n'a jamais été mesuré.
6. **Annuler après les invitations.** **Annuler** une fois les invitations parties : plus rien
   n'est envoyé, mais une invitation déjà partie peut encore être acceptée.

---

*For leads and raiders trying 1.5.0. Something doesn't work: a
[bug report](https://github.com/Spotnick2/ParsePartout/issues), with what `/pp failures` says.*

`/console scriptErrors 1` first, to see Lua errors.

## A lead (a leadership rank)

1. **The tab.** The Social window (the O key) has a Parse Partout tab under Blizzard's; `/pp lead`
   opens it too. A Blizzard tab, Esc or the close button closes it.
2. **The core.** Your note's, else the menu at the top right; "N members", **Online** then
   **Offline** (both fold, and stay so after a `/reload`). Online mains are ticked; an alt isn't
   and says "Notify only" (its tooltip explains).
3. **Ticking.** A click on a row ticks it; **Select all** (a dash when some are ticked); at the
   top right, "3 selected · 1 reminder".
4. **A start.** **Start invites**: the guild line, the whispers, the countdown, the invites, the
   convert to a raid when the party is full. Each row says what happens (Invited, In the group,
   Declined or expired, No answer).
5. **Cancel, then the rest.** **Cancel** during the warnings, then **Invite the rest**: only those
   who weren't invited.
6. **An alt.** A member on an alt gets the reminder, logs on to their main and whispers you
   **inv**: invited at once.
7. **Invite again.** On a declined or unanswered row.
8. **One person.** Hover a row, **Invite**: one invite, no announcement.
9. **Combat** pauses the warnings; its end resumes them.
10. **The options.** Options > Parse Partout > **Raid invitations**: the delay, the guild line,
    the whispers, the alts' reminder; all greyed when the main option is unticked, and the tab
    goes.

## A raider (Raider rank, a team in their note)

1. Their core, no boxes; **Invite** on each row, **Invite all (N)** at the bottom (its tooltip
   says there's no announcement or whisper).
2. **Invite all** solo or leading a group: the online mains invited, nothing in guild chat.
3. **A member on an alt**: the button says **Invite mains (N)** and doesn't count the alt; the
   **Invite** on its row invites it.
4. **Assistant in a raid someone else leads**: still **Invite**.
5. **In someone else's group** (not a raid assistant): **Suggest** on each row, no button at the
   bottom, and the group's leader gets the suggestion. A lead there sees the same.

## Edge cases (with one or two members willing to help)

Before cases 1 and 2, **the invited player turns off any addon that accepts invites by itself**
(another addon's auto-accept of guild invites, for one): otherwise they join without ever
declining or letting it expire.

1. **A decline.** They decline: their row says **Declined or expired** within seconds, with
   **Invite again** once the start has ended.
2. **An invite left unanswered.** They do nothing: about a minute later their row says
   **Declined or expired** (the game says the same for both).
3. **Accepted by itself.** With an addon that accepts guild invites: the row turns **In the
   group** while the start goes on for the others.
4. **Already in another group.** They're in a group that isn't yours: their row says **Already
   in a group**. Once the start has ended (and about a minute later, while the invite expires),
   **Invite again** for once they've left it.
5. **Logged off before their turn.** Ticked, they log off right after **Start invites**, before
   their whisper or invite. Expected: no Lua error. In your report, note what their row says
   **during** the start (say **Not warned**, **Invite error**) and **at the end** (say **Not
   invited**, **No answer**): this case was never measured.
6. **Cancel after the invites.** **Cancel** once the invites are out: nothing more is sent, but
   an invite already out can still be accepted.
