// Playwright settings for the Strata MESH tests. Run them through bin/add_fob.sh, not directly.
// @type {import('@playwright/test').PlaywrightTestConfig}
const { devices } = require('@playwright/test');

module.exports = {
  testDir: './tests',
  timeout: 30 * 1000,
  expect: { timeout: 5000 },
  retries: 0,
  reporter: 'list',
  use: { actionTimeout: 0, trace: 'off' },
  projects: [{ name: 'Chromium', use: { ...devices['Desktop Chrome'] } }],
};
