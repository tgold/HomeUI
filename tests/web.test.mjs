import test from 'node:test'
import assert from 'node:assert/strict'
import {createServer} from 'node:http'
import {once} from 'node:events'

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
  Object.assign(process.env,{
    HOMEUI_OPENHAB_URL:'http://127.0.0.1:'+mock.address().port,
    HOMEUI_OPENHAB_TOKEN:'test-token', HOMEUI_CONFIG:'config/dashboard.json',
    HOMEUI_COMMANDS:'off'
  })
  const {server}=await import('../web/server.mjs')
  server.listen(8088,'127.0.0.1')
  await once(server,'listening')
  t.after(()=>server.close())
  const origin='http://localhost:8088'
  const request=(path,options)=>fetch(origin+path,options)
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
