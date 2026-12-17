// Read aggregate costs only. Feed from billing export, never user content.
const values=process.argv.slice(2).map(Number)
if(!values.length||values.some(x=>!Number.isFinite(x)||x<0))throw Error('pass non-negative CNY bill totals')
const total=values.reduce((x,y)=>x+y,0),threshold=[100,80,50].find(x=>total>=300*x/100)||0
console.log(JSON.stringify({total,threshold,budget:300,stopNewPaidTasks:threshold===100}))
if(threshold>=80)process.exitCode=2
