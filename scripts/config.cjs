const fs=require('node:fs')
const [role,path]=process.argv.slice(2)
if(!['customer','admin'].includes(role)||!path) throw Error('Supply admin or customer and its google-services.json path')
const source=JSON.parse(fs.readFileSync(path,'utf8').replace(/^\uFEFF/,''))
const client=source.client?.find(c=>c.client_info.android_client_info.package_name==='in.greenstarvegetable.'+role)
if(!client)throw Error('No matching Android registration in this configuration')
const config={
  PROJECT_ID:source.project_info.project_id,
  SENDER_ID:source.project_info.project_number,
  APP_ID:client.client_info.mobilesdk_app_id,
  API_KEY:client.api_key[0].current_key,
  WEB_ID:client.oauth_client?.find(c=>c.client_type===3)?.client_id
}
if(!config.WEB_ID)throw Error('Enable Google authentication and download the updated Android configuration')
const other='config/'+(role==='customer'?'admin':'customer')+'.json'
if(fs.existsSync(other)&&JSON.parse(fs.readFileSync(other)).PROJECT_ID!==config.PROJECT_ID)throw Error('Project mismatch. Both apps must use one Firebase project.')
fs.mkdirSync('config',{recursive:true})
fs.writeFileSync('config/'+role+'.json',JSON.stringify(config,null,2)+'\n')
console.log('Configured',role,'for',config.PROJECT_ID)
