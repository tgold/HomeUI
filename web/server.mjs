import {createServer} from 'node:http'
import {readFileSync,createReadStream} from 'node:fs'
import {pipeline} from 'node:stream/promises'
import {join} from 'node:path'

const {HOMEUI_HOST='localhost:8088', HOMEUI_OPENHAB_URL, HOMEUI_OPENHAB_TOKEN,
       HOMEUI_CONFIG='/config/dashboard.json', WEB_ROOT='public', BIND='127.0.0.1'} = process.env
const files = new Map(Object.entries({
  '/':['homeui.html','text/html'], '/homeui.js':['homeui.js','text/javascript'],
  '/qtloader.js':['qtloader.js','text/javascript'], '/qtlogo.svg':['qtlogo.svg','image/svg+xml'],
  '/homeui.wasm':['homeui.wasm','application/wasm']
}))

function config() {
  return JSON.parse(readFileSync(HOMEUI_CONFIG,'utf8').replace(/^\uFEFF/,''), (key,value)=>{
    if (/password|credential|secret|token|apikey|authorization|^host$|^user(name)?$/i.test(key)) return
    if (/url$/i.test(key) || (typeof value==='string' && /^(https?|rtsp|mqtt|wss?):/i.test(value)))
      return key==='baseUrl' ? 'about:blank' : ''
    return value
  })
}

export const server = createServer(async (req,res)=>{
  const fail = code => { res.statusCode=code; res.end() }
  res.setHeader('Cache-Control','no-store')
  res.setHeader('X-Frame-Options','DENY')
  res.setHeader('X-Content-Type-Options','nosniff')
  if (req.headers.host!==HOMEUI_HOST || (req.headers.origin && req.headers.origin!=='http://'+HOMEUI_HOST))
    return fail(403)
  try {
    const path = req.url.split('?')[0]
    if (req.method==='GET' && files.has(path)) {
      const [name,type]=files.get(path)
      res.setHeader('Content-Type',type)
      const compressed = name==='homeui.wasm' && process.env.WEB_GZIP==='on'
        && /\bgzip\b/.test(req.headers['accept-encoding'] || '')
      if (compressed) res.setHeader('Content-Encoding','gzip')
      return await pipeline(createReadStream(join(WEB_ROOT,compressed ? name+'.gz' : name)),res)
    }
    if (req.method==='GET' && path==='/dashboard.json') {
      res.setHeader('Content-Type','application/json')
      try {
        return res.end(JSON.stringify(config()))
      } catch (error) {
        const reason = error instanceof SyntaxError ? 'invalid JSON' : ({
          EISDIR:'a directory was mounted instead of a file',
          EACCES:'the container user cannot read the file',
          ENOENT:'file missing'
        })[error.code] || 'read failed'
        console.error('Dashboard configuration:',HOMEUI_CONFIG,reason)
        res.statusCode=500
        return res.end(JSON.stringify({error:'Check the dashboard.json mount: '+reason+'.'}))
      }
    }
    const headers={Accept:'application/json'}
    if (HOMEUI_OPENHAB_TOKEN) headers.Authorization='Bearer '+HOMEUI_OPENHAB_TOKEN
    let body, target
    if (req.method==='GET' && path==='/rest/items') {
      target=path+'?fields=name,state'
    } else if (req.method==='GET' && /^\/rest\/persistence\/items\/\w+$/.test(path)) {
      target=req.url
    } else if (req.method==='POST' && /^\/rest\/items\/\w+$/.test(path)) {
      if (process.env.HOMEUI_COMMANDS!=='on' || !HOMEUI_OPENHAB_URL || !req.headers.origin) return fail(403)
      target=path
      headers['Content-Type']='text/plain'
      body=''
      req.setEncoding('utf8')
      for await (const chunk of req) {
        body+=chunk
        if (body.length>4096) return fail(413)
      }
    } else return fail(404)
    if (!HOMEUI_OPENHAB_URL) return fail(503)
    const upstream=await fetch(HOMEUI_OPENHAB_URL+target,{
      method:req.method,headers,body,redirect:'error',signal:AbortSignal.timeout(10000)
    })
    if (!upstream.ok) return fail(upstream.status)
    res.setHeader('Content-Type','application/json')
    res.statusCode=upstream.status
    res.end(Buffer.from(await upstream.arrayBuffer()))
  } catch {
    if (!res.headersSent) fail(502)
    else res.destroy()
  }
})
if (import.meta.main) server.listen(8088,BIND)
