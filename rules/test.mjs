import {readFileSync} from 'node:fs'
import {test, before, after} from 'node:test'
import {initializeTestEnvironment,assertFails as denied,assertSucceeds as ok} from '@firebase/rules-unit-testing'
import {doc,collection,setDoc,getDoc,getDocs,updateDoc,deleteDoc,query,where,writeBatch,serverTimestamp as now,setLogLevel} from 'firebase/firestore'
setLogLevel('error')
const phone='9876543210', other='9123456789'
let env,a,b,owner,anon,unverified
const write=(db,path,data)=>setDoc(doc(db,path),data)
const read=(db,path)=>getDoc(doc(db,path))
const patch=(db,path,data)=>updateDoc(doc(db,path),data)
const order={customer:phone,method:'cash',source:'app',status:'pending',createdAt:now(),items:[{id:'tomato',qty:500}]}
const invoice={gross:20000,manual:0,reward:5000,paid:15000,method:'cash',status:'paid',welcome:0,balance:95000,createdAt:now(),customer:phone}
before(async()=>{
  env=await initializeTestEnvironment({projectId:'demo-greenstar',firestore:{host:'127.0.0.1',port:8180,rules:readFileSync('firestore.rules','utf8')}})
  await env.clearFirestore()
  const auth=(id,verified=true)=>env.authenticatedContext(id,{email:id+'@example.org',email_verified:verified}).firestore()
  owner=auth('owner');a=auth('a');b=auth('b');anon=env.unauthenticatedContext().firestore();unverified=auth('owner',false)
  await env.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore()
    for(const [path,data] of Object.entries({'admins/owner':{enabled:true},'business_settings/shop':{open:true,percent:25,welcome:100000},
    ['customers/'+phone]:{uid:'a',active:true},['customers/'+other]:{uid:'b',active:true},
    ['reward_wallets/'+phone]:{balance:100000,earned:100000,redeemed:0,purchases:1},
    'products/tomato':{price:3200,stock:1000},'inventory/tomato':{cost:2400},'invoices/history':invoice,'reward_transactions/history':{customer:phone}}))
      await write(db,path,data)
  })
})
after(async()=>{await env?.cleanup()})
test('only verified users can read the public catalog, costs remain private',async()=>{
  await denied(read(anon,'products/tomato'));await denied(read(unverified,'inventory/tomato'))
  await ok(read(a,'products/tomato'));await ok(read(owner,'inventory/tomato'));await denied(read(a,'inventory/tomato'))
  await denied(patch(owner,'products/tomato',{stock:-1}))
  await denied(patch(owner,'business_settings/shop',{percent:26}))
})
test('no self-grant of admin or reassignment of a mobile number',async()=>{
  await denied(write(a,'admins/a',{enabled:true}));await denied(write(owner,'admins/b',{enabled:true}))
  await denied(patch(b,'customers/'+phone,{uid:'b'}))
  const request={name:'B',email:'b@example.org',phone,state:'pending',createdAt:now()}
  await denied(write(b,'link_requests/b',{...request,state:'approved'}))
  await ok(write(b,'link_requests/b',request))
  await denied(patch(b,'link_requests/b',{state:'approved'}))
  await denied(read(a,'link_requests/b'));await ok(patch(owner,'link_requests/b',{state:'rejected'}))
})
test('private history only visible to its active linked customer',async()=>{
  for(const path of ['customers/'+phone,'reward_wallets/'+phone,'invoices/history','reward_transactions/history']){
    await ok(read(a,path));await denied(read(b,path));await denied(read(anon,path))
  }
  await denied(getDocs(collection(a,'invoices')))
  await ok(getDocs(query(collection(a,'invoices'),where('customer','==',phone))))
  await ok(patch(owner,'customers/'+phone,{active:false}))
  await denied(read(a,'invoices/history'));await denied(read(a,'reward_wallets/'+phone))
  await ok(patch(owner,'customers/'+phone,{active:true}))
})
test('customers can only create pending orders for their own phone while open',async()=>{
  const path='orders/12345678901234567890'
  await denied(write(b,path,order))
  for(const data of [{status:'completed'},{paid:0},{items:[]},{items:[{id:'a',qty:1.5}]},{items:[{id:'a',qty:-1}]},{items:[{id:'../a',qty:1}]},{items:[{id:'a',qty:1,price:1}]},{items:Array(13).fill({id:'a',qty:1})}])
    await denied(write(a,path,{...order,...data}))
  await ok(patch(owner,'business_settings/shop',{open:false}));await denied(write(a,path,order))
  await ok(patch(owner,'business_settings/shop',{open:true}));await ok(write(a,path,order))
  await denied(write(a,path,order));await denied(patch(a,path,{status:'completed'}));await denied(read(b,path))
  await ok(patch(owner,path,{status:'accepted'}))
})
test('direct edits of business records and financial data are denied',async()=>{
  for(const path of ['products/tomato','inventory/tomato','reward_wallets/'+phone,'invoices/history','payments/x','sales/x','daily_reports/x','stock_transactions/x','expenses/x','audit_logs/x','reward_transactions/x','business_settings/shop','voids/x','unknown/x']){
    await denied(write(a,path,{...invoice,createdAt:now()}))
    await denied(deleteDoc(doc(a,path)))
  }
  await denied(patch(owner,'reward_wallets/'+phone,{balance:-1}))
  await ok(write(owner,'audit_logs/test',{createdAt:now()}));await denied(patch(owner,'audit_logs/test',{action:'modified'}))
  await denied(deleteDoc(doc(owner,'audit_logs/test')))
})
test('sales require matching atomic payments, bounded discounts and immutable totals',async()=>{
  const save=async data=>{
    const batch=writeBatch(owner)
    batch.set(doc(owner,'invoices/atomic'),data)
    batch.set(doc(owner,'payments/atomic'),{status:'paid',method:'cash',amount:data.paid,createdAt:now()})
    return batch.commit()
  }
  await denied(write(owner,'invoices/atomic',invoice))
  await denied(save({...invoice,reward:5001,paid:14999}));await denied(save({...invoice,paid:1}))
  await ok(save(invoice));await denied(save(invoice));await denied(patch(owner,'invoices/atomic',{paid:0}))
  const reversal={status:'refunded',reason:'Returned',reversedAt:now()}
  await denied(patch(owner,'invoices/atomic',reversal))
  const batch=writeBatch(owner)
  for(const col of ['invoices','payments'])batch.update(doc(owner,col+'/atomic'),reversal)
  await ok(batch.commit());await denied(patch(owner,'invoices/atomic',reversal))
})
