import test from "node:test";
import assert from "node:assert/strict";
import { executeRpc } from "../src/operations-rpc.mjs";

function mockDb({existingDriver=null}={}){
 const calls=[];
 const db={
  calls,
  prepare(sql){return {sql,params:[],bind(...params){this.params=params;return this;},async first(){
   calls.push({kind:"first",sql,params:this.params});
   if(sql.includes("FROM branches"))return {id:"branch-1"};
   if(sql.includes("FROM users WHERE phone"))return null;
   if(sql.includes("FROM drivers WHERE phone"))return existingDriver;
   return null;
  },async run(){calls.push({kind:"run",sql,params:this.params});return {success:true};}};},
  async batch(statements){calls.push({kind:"batch",statements:statements.map(x=>({sql:x.sql,params:x.params}))});return [];}
 };
 return db;
}

test("global admin creates a branch manager with the fixed initial password",async()=>{
 const DB=mockDb();
 const result=await executeRpc({DB},{id:"admin-1",role:"admin",access_scope:"global"},"manager_create_branch_manager",{
  full_name:"مسئول شعبه آزمایشی",branch_id:"branch-1"
 });
 assert.equal(result.username,"مسئول شعبه آزمایشی");
 assert.equal(result.initial_password,"1077");
 const batch=DB.calls.find(x=>x.kind==="batch");
 assert.ok(batch);
 assert.equal(batch.statements.length,2);
 assert.match(batch.statements[0].sql,/role,access_scope,branch_id/);
 assert.match(batch.statements[1].sql,/branch_manager_members/);
 assert.notEqual(batch.statements[0].params[3],"1077");
});

test("branch manager cannot provision another branch manager account",async()=>{
 const DB=mockDb();
 await assert.rejects(()=>executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_branch_manager",{
  full_name:"مسئول شعبه آزمایشی",branch_id:"branch-1"
 }),/فقط مدیر کل/);
 assert.equal(DB.calls.some(x=>x.kind==="batch"),false);
});

test("manager creates a courier login with the normalized mobile as username and initial password",async()=>{
 const DB=mockDb();
 const result=await executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_courier_account",{
  full_name:"پیک آزمایشی",phone:"+989121234567",branch_id:"branch-1"
 });
 assert.equal(result.username,"09121234567");
 assert.equal(result.initial_password,"09121234567");
 assert.equal(result.credential_delivery,"show_once");
 const batch=DB.calls.find(x=>x.kind==="batch");
 assert.ok(batch);
 assert.equal(batch.statements.length,2);
 assert.match(batch.statements[0].sql,/INSERT INTO users/);
 assert.equal(batch.statements[0].params[1],"09121234567");
 assert.notEqual(batch.statements[0].params[4],"09121234567");
 assert.match(batch.statements[1].sql,/INSERT INTO drivers/);
});

test("normalizes Persian mobile digits for courier credentials",async()=>{
 const DB=mockDb();
 const result=await executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_courier_account",{
  full_name:"پیک آزمایشی",phone:"۰۹۱۲۱۲۳۴۵۶۷",branch_id:"branch-1"
 });
 assert.equal(result.username,"09121234567");
 assert.equal(result.initial_password,"09121234567");
});

test("manager cannot create a courier account for another branch",async()=>{
 const DB=mockDb();
 await assert.rejects(()=>executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_courier_account",{
  full_name:"پیک آزمایشی",phone:"09121234567",branch_id:"branch-2"
 }),/اجازه ساخت حساب پیک/);
 assert.equal(DB.calls.some(x=>x.kind==="batch"),false);
});

test("courier account creation rejects malformed Iranian mobile numbers",async()=>{
 const DB=mockDb();
 await assert.rejects(()=>executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_courier_account",{
  full_name:"پیک آزمایشی",phone:"12345",branch_id:"branch-1"
 }),/شماره موبایل/);
 assert.equal(DB.calls.some(x=>x.kind==="batch"),false);
});

test("courier account creation is not available to courier users",async()=>{
 const DB=mockDb();
 await assert.rejects(()=>executeRpc({DB},{id:"courier-1",role:"courier",driver_id:"driver-1"},"manager_create_courier_account",{
  full_name:"پیک آزمایشی",phone:"09121234567",branch_id:"branch-1"
 }),/فقط مدیر/);
});


test("links an existing unlinked driver profile and audits the actual driver id", async () => {
 const DB=mockDb({existingDriver:{id:"driver-existing",user_id:null}});
 const result=await executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_courier_account",{
  full_name:"پیک دارای پرونده",phone:"09121234567",branch_id:"branch-1"
 });
 assert.equal(result.driver_id,"driver-existing");
 const batch=DB.calls.find(x=>x.kind==="batch");
 assert.match(batch.statements[1].sql,/UPDATE drivers SET user_id/);
 assert.equal(batch.statements[1].params[0],result.user_id);
 assert.equal(batch.statements[1].params[5],"driver-existing");
 const audit=DB.calls.find(x=>x.kind==="run"&&x.sql.includes("INSERT INTO audit_events"));
 assert.ok(audit);
 assert.equal(audit.params[2],"driver-existing");
});


test("normalizes the 0098 international mobile prefix for courier credentials", async () => {
 const DB=mockDb();
 const result=await executeRpc({DB},{id:"manager-1",role:"manager",branch_id:"branch-1"},"manager_create_courier_account",{
  full_name:"پیک آزمایشی",phone:"00989121234567",branch_id:"branch-1"
 });
 assert.equal(result.username,"09121234567");
 assert.equal(result.initial_password,"09121234567");
});
