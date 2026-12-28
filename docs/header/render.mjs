#!/usr/bin/env node
// Writes docs/images/header-*.png and social.png from header.html.
// Run with Node 22+, Chrome and ImageMagick 7. Set CHROME to override the browser.
import { readFileSync, writeFileSync, existsSync, mkdtempSync, rmSync, readdirSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const cache = join(homedir(), 'Library/Caches/ms-playwright')
const chrome = process.env.CHROME || [
  ...(existsSync(cache) ? readdirSync(cache).filter(x=>x.startsWith('chromium_headless_shell-')).sort().reverse()
    .map(x=>join(cache,x,'chrome-headless-shell-mac-arm64/chrome-headless-shell')) : []),
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/usr/bin/chromium', '/usr/bin/google-chrome'
].find(existsSync)
if (!chrome) throw Error('Set CHROME to an installed Chrome or Chromium executable.')
const icon = '../../Keywink/Assets.xcassets/AppIcon.appiconset/icon_1024.png'
const temp = mkdtempSync(join(process.cwd(),'.render-'))
try {
  const page = join(temp,'art.html')
  writeFileSync(page,readFileSync('header.html','utf8').replace(icon,'data:image/png;base64,'+readFileSync(icon).toString('base64')))
  for (const [name,w,h] of [['header-light',2000,664],['header-dark',2000,664],['social',1280,640]]) {
    const png = join(temp,name+'.png')
    execFileSync(chrome, ['--headless','--disable-gpu','--disable-background-networking','--no-first-run',
      '--no-default-browser-check','--disable-crash-reporter','--hide-scrollbars','--force-color-profile=srgb',
      '--user-data-dir='+join(temp,'profile'),'--default-background-color=00000000',
      '--force-device-scale-factor=2','--window-size='+w+','+h,'--screenshot='+png,
      pathToFileURL(page).href+'#'+name],{env:{...process.env,TMPDIR:temp, XDG_CACHE_HOME:temp},stdio:'pipe',timeout:20000})
    // Suppress tiny alpha halos from resampling the transparent rounded corners.
    execFileSync('magick',[png,'-filter','Lanczos','-resize',w+'x'+h,
      '-channel','A','-level','3%,97%','+channel','-strip',
      (name==='social'?'PNG24:':'PNG32:')+'../images/'+name+'.png'])
    console.log(name+'.png',w,h)
  }
} finally {
  rmSync(temp,{recursive:true,force:true,maxRetries:4})
}
