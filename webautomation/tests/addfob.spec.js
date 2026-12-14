import { test, expect } from '@playwright/test';

// Add a fob to a unit in the MESH admin site. Run it through bin/add_fob.sh, which looks the MESH login up in the `auth` vault and
// passes it (with the unit and fob) in the environment: MESH_USER, MESH_PASS, UNITNUM, FOBNUM.

test('addfob', async ({ page }) => {
  var starturl = 'http://mesh/mesh/jsp/login.jsp';
  var user     = process.env.MESH_USER;
  var pass     = process.env.MESH_PASS;  // allowlist secret: from the environment, no literal
  var unitnum  = process.env.UNITNUM;
  var fobnum   = process.env.FOBNUM;
  for (const [name, value] of Object.entries({ MESH_USER: user, MESH_PASS: pass, UNITNUM: unitnum, FOBNUM: fobnum })) {
    if (!value) throw new Error(`${name} is not set (run this through bin/add_fob.sh)`);
  }

  // Go to start page
  await page.goto(starturl);
  // Click text=User ID
  await page.locator('text=User ID').click();
  // Click input[name="formLoginName"]
  await page.locator('input[name="formLoginName"]').click();
  // Fill input[name="formLoginName"]
  await page.locator('input[name="formLoginName"]').fill(user);
  // Click text=Password
  await page.locator('text=Password').click();
  // Click input[name="formLoginPassword"]
  await page.locator('input[name="formLoginPassword"]').click();
  // Fill input[name="formLoginPassword"]
  await page.locator('input[name="formLoginPassword"]').fill(pass);
  // Click input:has-text("LOGIN")
  await page.locator('input:has-text("LOGIN")').click();
  await expect(page).toHaveURL('http://mesh/mesh/servlet/mesh.webadmin.MESHAdminServlet?requestedAction=viewZones');
  // Click text=Users
  await page.locator('text=Users').click();
  await expect(page).toHaveURL('http://mesh/mesh/servlet/mesh.webadmin.MESHAdminServlet?requestedAction=viewUsers');
  // Click the user entry for the unit (its name is the suite followed by a 5-digit card number)
  await page.locator('text=/' + unitnum + ' \\d{5}/').click();
  await expect(page).toHaveURL('http://mesh/mesh/servlet/mesh.webadmin.MESHAdminServlet?requestedAction=editUser');
  // Click input[name="cardnumber"]
  await page.locator('input[name="cardnumber"]').click();
  // Click text=New Card
  await page.locator('text=New Card').click();
  // Click input[name="cardnumber"]
  await page.locator('input[name="cardnumber"]').click();
  // Fill input[name="cardnumber"]
  await page.locator('input[name="cardnumber"]').fill(fobnum);
  // Click text=Add Card
  page.once('dialog', dialog => {
    console.log(`Dialog message: ${dialog.message()}`);
    dialog.dismiss().catch(() => {});
  });
  await page.locator('text=Add Card').click();
  // Click text=QUIT
  await page.locator('text=QUIT').click();
  await expect(page).toHaveURL('http://mesh/mesh/servlet/mesh.webadmin.MESHAdminServlet?requestedAction=logout');
});
