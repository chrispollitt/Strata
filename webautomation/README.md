# webautomation

Playwright tests that drive the MESH admin site (`http://mesh/mesh/`) for Strata. This was the separate, untracked
`~/github/chrispollitt/WebAutomation` folder; only the part `bin/add_fob.sh` used lives here.

| Test | What it does | Run it with |
|---|---|---|
| `tests/addfob.spec.js` | Logs in to MESH, opens the unit's user, adds a new card (fob) and logs out | `bin/add_fob.sh UNIT FOB [debug]` |

## Setup

```sh
cd webautomation && npm install
```

`@playwright/test` is pinned to 1.25.1 on purpose: the Chromium that version needs (`chromium-1019`) is already in
`%LOCALAPPDATA%\ms-playwright`. A newer version needs `npx playwright install chromium` and a re-check of the test.

## Credentials

The test never reads the vault itself. `bin/add_fob.sh` fetches the MESH web login with
`auth get https mesh landmark --with-login` and passes it to the test in `MESH_USER` and `MESH_PASS`, together with
`UNITNUM` and `FOBNUM`. Running `npx playwright test` by hand therefore fails at once with "MESH_USER is not set".
(The old test used the `Foo_Bar` module, which no longer exists.)

Nothing secret belongs in this folder: no passwords, cookies or saved browser state.
