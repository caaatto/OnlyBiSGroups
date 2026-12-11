# Only BiS Groups

The best way to farm BiS is with friends. Only BiS Groups takes the open items from the [Only BiS](https://github.com/caaatto/OnlyBiS) lists of guild members and friends and plans dungeon groups from them, so nobody rolls against a group member.

Deutsche Fassung: [README.de.md](README.de.md)

Needs the Only BiS addon.

## How it works

- **Nothing is shared by itself.** The addon stays silent until you join the guild pool or accept an invite. Only then it sends the dungeon drops you still need from your active Only BiS list.
- **Guild pool**: everyone in the guild who joins sees everyone else who joined.
- **Whisper invite**: invite a player by name. They get a question and share only after they say yes.
- **Groups**: one tank, one healer, three damage dealers per group. Players who want the same item are put into different groups where possible, players who need the same dungeons end up together.
- **Plan per group**: the dungeons worth running, sorted by how many members need something there, and the items two members both still want.
- **Dungeons view**: the best run for every dungeon with everyone in the pool, even when some want the same item. It shows who gains the most, which items several players want and who else needs something there.
- **My group**: one shared plan for your five, laid out like the Plan view of Only BiS: every dungeon, every boss, every item and who wants it. It follows your real party once you are grouped, otherwise the group from the plan.
- **Team**: a fixed roster of up to twenty players that stays after a relog. You keep everyone's last known wishes, see who is online, and click members in or out to plan for whoever plays today. Joining a team is asked once; after that team members share their open items with each other whenever they are online, until they leave the team.
- **Filter**: switch between all upgrades and only BiS. With only BiS, groups, dungeons and conflicts count nothing but the best item per slot that a dungeon can drop. If the real BiS of a slot is crafted or bought, the best drop takes its place.
- **Role**: taken from your Only BiS list, or set by hand with the role button.
- **Spec for the team**: with the dropdown above the pool you pick which of your lists you share, for example your healer list while your own window stays on damage. Needs Only BiS 14.7.2 or newer.
- **Share plan**: sends your plan to everyone in the pool, so all look at the same groups.

## Commands

`/bisgroups` opens the window. It is also in the addon compartment, and the Only BiS window gets a tab on its right edge that switches to the groups and back.

## License

Only BiS Groups uses its own license, see `LICENSE`. You may use it freely, read and fork the source, change it for yourself and send contributions. Publishing the addon or a modified version somewhere else is not allowed while the project is maintained, meaning a release within the last twelve months, or within one month after a game update left the addon completely non functional. After that, modified versions may be published under a different name with a link back here. Selling the addon or a fork, or putting it behind a paywall, is never allowed.
