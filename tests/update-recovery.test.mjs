import test from 'node:test';
import assert from 'node:assert/strict';
import {stat} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {isHubTarget} from '../cdp.mjs';
import {allowMediaOrigin,serveMedia} from '../media-server.mjs';

test('old and updated loopback hubs match, arbitrary web pages do not',()=>{
  const match=(url,ws='ws://127.0.0.1:12345/devtools/page/t')=>
    isHubTarget({type:'page',id:'t',url,webSocketDebuggerUrl:ws},'12345');
  for(const scheme of ['http','https']){
    assert.ok(match(scheme+'://127.0.0.1:23456/'));
    assert.ok(match(scheme+'://127.0.0.1:23456/c/fd27241b-f16b-43b4-8b46-dedc87263ea6?project=outside-of-project'));
    assert.ok(match(scheme+'://127.0.0.1:23456/customizations'));
  }
  for(const url of ['http://example.com/','http://127.0.0.1:23456/login','http://127.0.0.1:23456/auth/callback','http://127.0.0.1:23456@example.com/','data:text/html,hub'])assert.ok(!match(url));
  assert.ok(!match('http://127.0.0.1:23456/','ws://127.0.0.1:3333/devtools/page/t'));
});

test('media ranges allow only registered loopback origins',async()=>{
  const file=fileURLToPath(import.meta.url);
  const {url}=await serveMedia(file,'text/plain',await stat(file));
  for(const origin of ['http://127.0.0.1:20001','https://127.0.0.1:20002','https://example.com']){
    allowMediaOrigin(origin);
    const res=await fetch(url,{headers:{origin,range:'bytes=0-5'}});
    assert.equal(res.status,206);
    assert.equal(res.headers.get('access-control-allow-origin'),origin.includes('example')?null:origin);
    assert.equal(await res.text(),'import');
  }
});
