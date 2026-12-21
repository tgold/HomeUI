import test from 'node:test'
import assert from 'node:assert/strict'
import {createServer} from 'node:http'
import {once} from 'node:events'
import {mkdtempSync,writeFileSync,copyFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'

test('web proxy limits routes, filters config and gates commands', async t=>{
  const calls=[]
  const mock=createServer(async (req,res)=>{
    let body=''
    for await (const chunk of req) body+=chunk
    calls.push([req.url,req.headers.authorization,body])
    res.end('[]')
  }).listen(0,'127.0.0.1')
  await once(mock,'listening')
  t.after(()=>mock.close())
  const dir=mkdtempSync(join(tmpdir(),'homeui-web-'))
  const config=join(dir,'dashboard.json')
  t.after(()=>rmSync(dir,{recursive:true,force:true}))
  Object.assign(process.env,{
    HOMEUI_OPENHAB_URL:'http://127.0.0.1:'+mock.address().port,
    HOMEUI_OPENHAB_TOKEN:'test-token', HOMEUI_CONFIG:config,
    HOMEUI_HOST:'127.0.0.1:18088',
    HOMEUI_COMMANDS:'off'
  })
  const {server}=await import('../web/server.mjs')
  server.listen(18088,'127.0.0.1')
  await once(server,'listening')
  t.after(()=>server.close())
  const origin='http://127.0.0.1:18088'
  const request=(path,options)=>fetch(origin+path,options)
  const missing=await request('/dashboard.json')
  assert.equal(missing.status,500)
  assert.match((await missing.json()).error,/file missing/)
  writeFileSync(config,'{broken')
  assert.match((await (await request('/dashboard.json')).json()).error,/invalid JSON/)
  copyFileSync('config/dashboard.json',config)
  const dashboard=await (await request('/dashboard.json')).json()
  assert.ok(dashboard.pages.length)
  assert.doesNotMatch(JSON.stringify(dashboard),/https?:\/\/|test-token/)
  assert.equal((await request('/rest/items')).status,200)
  assert.equal((await request('/rest/things')).status,404)
  const post={method:'POST',body:'ON',headers:{origin}}
  assert.equal((await request('/rest/items/Lamp',post)).status,403)
  process.env.HOMEUI_COMMANDS='on'
  assert.equal((await request('/rest/items/Lamp',{...post,headers:{origin:'http://other'}})).status,403)
  assert.equal((await request('/rest/items/Lamp',post)).status,200)
  assert.deepEqual(calls,[
    ['/rest/items?fields=name,state','Bearer test-token',''],
    ['/rest/items/Lamp','Bearer test-token','ON']
  ])
})
