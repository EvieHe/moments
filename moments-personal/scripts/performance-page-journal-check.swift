import Foundation
// Minimal model stubs; compile the production journal implementation itself.
struct PersonalPage: Codable,Equatable {var objects:[Int]}
enum PaperFinish:String,Codable {case fine, rough}
struct JournalBook:Codable,Equatable {let id:UUID; var lastPage:UUID; var updated:Int}
struct PersonalNotebook:Codable,Equatable {
    var pages:[String:PersonalPage]=[:]
    var drafts:[String:String]=[:]
    var draftFinishes:[String:PaperFinish]?
    var books:[JournalBook]?
    var diaryLastPage:String?
    var unrelated=0
}
enum PageRef {case notebook(UUID,UUID)
    init?(key:String){let p=key.split(separator:"/");guard p.count==2,let a=UUID(uuidString:String(p[0])),let b=UUID(uuidString:String(p[1])) else{return nil};self = .notebook(a,b)}
}
enum PersonalStorageError:Error {case invalid}
var count=0
func check(_ condition:Bool,_ label:String){guard condition else{fatalError(label)};count+=1}
func rejects(_ f:()throws->Void,_ label:String){do{try f();fatalError(label)}catch{count+=1}}
let fm=FileManager.default
let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at:root,withIntermediateDirectories:true)
defer{try? fm.removeItem(at:root)}
let file=root.appendingPathComponent("NotebookPageEdits.json"), id=UUID()
let book=UUID(),p1=UUID(),p2=UUID()
let keys=["2026-12-15","2026-12-16",book.uuidString+"/"+p1.uuidString,book.uuidString+"/"+p2.uuidString]
var seed=PersonalNotebook();seed.books=[JournalBook(id:book,lastPage:p1,updated:0)]
for k in keys {seed.pages[k]=PersonalPage(objects:[1,2,3]);seed.drafts[k]="before"}
for run in 0..<100 {
    var latest=seed
    var log=JournalPageEditLog(checkpoint:id)
    for step in 0..<20 {
        let k=keys[(step+run)%keys.count]
        var next=latest
        if step%7==0 {next.pages[k]=nil} else {next.pages[k]=PersonalPage(objects:[run,step])}
        next.drafts[k]=step%3==0 ? nil:"edit-\(step)"
        if step%2==0 {if next.draftFinishes==nil{next.draftFinishes=[:]};next.draftFinishes?[k] = .rough}
        else {next.draftFinishes?[k]=nil}
        if k.contains("/"){next.books?[0].updated=step}
        let patch=JournalPageEditLog.Patch.make(day:k,before:latest,after:next)!
        log.pages[k]=patch;if let book=patch.book{log.books[book.id]=book}
        log.hasDraftFinishes=next.draftFinishes != nil
        latest=next
        if step%5==0 {latest.diaryLastPage=k;log.diaryAnchor = .init(key:k)}
        if step%6==0 {latest.books?[0].lastPage=p2;log.books[book]=latest.books![0]}
        let data=try JSONEncoder().encode(log);try data.write(to:file,options:.atomic)
        let reopened=try JournalPageEditLog.read(at:file,checkpoint:id)!
        var restored=seed;try reopened.apply(to:&restored)
        check(restored==latest,"replay run \(run) step \(step)")
        let stale=try JournalPageEditLog.read(at:file,checkpoint:UUID())
        check(stale==nil,"old checkpoint replayed")
        var forbidden=next;forbidden.unrelated+=1
        check(JournalPageEditLog.Patch.make(day:k,before:next,after:forbidden)==nil,"unrelated write lost")
    }
}
rejects({ _=try JournalPageEditLog.read(at:file,checkpoint:nil) },"missing base accepted")
try Data("broken".utf8).write(to:file,options:.atomic)
rejects({ _=try JournalPageEditLog.read(at:file,checkpoint:id) },"corrupt log accepted")
try Data(repeating:0,count:JournalPageEditLog.maximumBytes+1).write(to:file,options:.atomic)
rejects({ _=try JournalPageEditLog.read(at:file,checkpoint:id) },"oversize log accepted")
var large=JournalPageEditLog(checkpoint:id);let patch=JournalPageEditLog.Patch(page:nil,draft:nil,finish:nil,book:nil)
for i in 0..<9{large.pages[String(i)]=patch}
try JSONEncoder().encode(large).write(to:file,options:.atomic)
rejects({_ = try JournalPageEditLog.read(at:file,checkpoint:id)},"unbounded page count accepted")
var unknown=JournalPageEditLog(checkpoint:id);let new=UUID();unknown.books[new]=JournalBook(id:new,lastPage:p1,updated:0)
rejects({var v=seed;try unknown.apply(to:&v)},"unknown book accepted")
try fm.removeItem(at:file)
let missing=try JournalPageEditLog.read(at:file,checkpoint:id)
check(missing==nil,"missing journal not empty")
let manifest=root.appendingPathComponent("Notebook.json")
try Data("original".utf8).write(to:manifest,options:.atomic)
let stamp=try JournalCheckpointStamp.read(manifest)
let same=try JournalCheckpointStamp.read(manifest)
check(stamp==same,"stable manifest changed identity")
try Data("replacement".utf8).write(to:manifest,options:.atomic)
let replaced=try JournalCheckpointStamp.read(manifest)
check(stamp != replaced,"atomic replacement accepted as same checkpoint")
try fm.removeItem(at:manifest)
try fm.createDirectory(at:manifest,withIntermediateDirectories:false)
rejects({_ = try JournalCheckpointStamp.read(manifest)},"directory accepted as checkpoint")
print("PASS: \(count) checks; exact production JournalPageEditLog with minimal model stubs and real atomic temporary-file writes")
