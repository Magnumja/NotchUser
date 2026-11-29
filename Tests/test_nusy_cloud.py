#!/usr/bin/env python3
"""Request and answer shapes of the three providers, with fixtures. No network and no keys."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
func check(_ y:Bool,_ l:String) { if !y { print("FAIL",l);exit(1) } }
func d(_ s:String)->Data { Data(s.utf8) }
func chat(_ p:NusyCloudProvider)->NusyCloudConversation { var c=NusyCloudConversation(provider:p,model:p.defaultModel,system:"S");c.say(user:"oi");return c }
// Claude
var a=chat(.anthropic);var b=a.body(plain:false)
check(b["temperature"] == nil && b["tool_choice"] == nil,"no removed fields")
check((b["output_config"] as? [String:String])?["effort"] == "low" && b["fallbacks"] == nil,"haiku effort, no fallback")
check(a.body(plain:true)["output_config"] == nil,"plain drops effort")
check(NusyCloudProvider.anthropic.headers(key:"k") == ["x-api-key":"k","anthropic-version":"2026-10-21"],"claude headers")
var t=try! a.receive(d(#"{"stop_reason":"tool_use","usage":{"input_tokens":10,"output_tokens":5},"content":[{"type":"thinking","thinking":"","signature":"sig=="},{"type":"tool_use","id":"t1","name":"find_files","input":{"query":"contrato","folder":""}},{"type":"tool_use","id":"t2","name":"terminal_status","input":{}}]}"#))
func near(_ a:Double?,_ b:Double)->Bool{a.map{abs($0-b)<1e-9} ?? false}
check(near(NusyCloudPrice.usd(.anthropic,model:"claude-haiku-5-5",input:1_000_000,output:100_000,searches:2),0.17),"price with searches")
check(near(NusyCloudPrice.usd(.anthropic,model:"claude-haiku-5-5-20261001",input:0,output:1_000_000),0.5),"dated model")
check(near(NusyCloudPrice.usd(.deepseek,model:"deepseek-flash",input:1_000_000,output:0,searches:5),0.30),"deepseek searches are free")
check(NusyCloudPrice.usd(.openai,model:"gpt-6-luna-pro",input:1,output:1) == nil,"unknown model has no price")
check(t.calls.count == 2 && t.calls[0].arguments["query"] == "contrato" && t.tokens == 15,"claude calls")
check(((a.items.last?["content"] as? [[String:Any]])?.first?["signature"] as? String) == "sig==","thinking kept as sent")
a.answer(t.calls.map { ($0,"r") })
check((a.items.last?["content"] as? [Any])?.count == 2,"both results in one message")
check((try? a.receive(d(#"{"stop_reason":"refusal","content":[]}"#))) == nil,"refusal")
var cut=chat(.anthropic);let ct=try! cut.receive(d(#"{"stop_reason":"max_tokens","content":[{"type":"tool_use","id":"t","name":"bring_to_shelf","input":{}}]}"#))
check(ct.calls.isEmpty,"cut call never runs")
let opus=NusyCloudConversation(provider:.anthropic,model:"claude-opus-5-5",system:"")
check(opus.body(plain:false)["fallbacks"] as? String == "default" && opus.usesFallback,"fallback model")
// OpenAI
var o=chat(.openai);b=o.body(plain:false)
check(b["store"] as? Bool == false && b["instructions"] as? String == "S","openai not stored")
check(((b["tools"] as? [[String:Any]])?.first?["strict"] as? Bool) == true,"strict tools")
t=try! o.receive(d(#"{"status":"completed","usage":{"input_tokens":30,"output_tokens":3},"output":[{"type":"reasoning","id":"r","encrypted_content":"x"},{"type":"function_call","call_id":"c1","name":"find_files","arguments":"{\"query\":\"nota\",\"folder\":\"\"}"}]}"#))
check(t.calls.first?.id == "c1" && t.calls.first?.arguments["query"] == "nota" && t.tokens == 33,"openai call")
check(o.items.contains { $0["encrypted_content"] as? String == "x" },"reasoning item kept")
o.answer([(t.calls[0],"r")]);check(o.items.last?["type"] as? String == "function_call_output","openai result")
t=try! o.receive(d(#"{"status":"completed","output":[{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Pronto."}]}]}"#))
check(t.text == "Pronto." && t.calls.isEmpty,"openai text")
var inc=chat(.openai);check(try! inc.receive(d(#"{"status":"incomplete","output":[{"type":"function_call","call_id":"c","name":"x","arguments":"{"}]}"#)).calls.isEmpty,"incomplete never runs")
// DeepSeek
var k=chat(.deepseek);b=k.body(plain:false)
check((b["thinking"] as? [String:String])?["type"] == "disabled","quick mode");check((k.items.first?["role"] as? String) == "system","system first")
t=try! k.receive(d(#"{"usage":{"prompt_tokens":5,"completion_tokens":2},"choices":[{"finish_reason":"tool_calls","message":{"role":"assistant","content":null,"reasoning_content":"rc","tool_calls":[{"id":"d1","type":"function","function":{"name":"terminal_status","arguments":"{}"}}]}}]}"#))
check(t.calls.first?.name == "terminal_status","deepseek call");check(k.items.last?["reasoning_content"] as? String == "rc","reasoning kept")
k.answer([(t.calls[0],"r")]);check(k.items.last?["tool_call_id"] as? String == "d1","deepseek result")
for c in [a.body(plain:false),o.body(plain:false),k.body(plain:false)] { check(JSONSerialization.isValidJSONObject(c),"valid json") }
for p in NusyCloudProvider.allCases { check(p.chatURL.scheme == "https" && p.modelsURL.host == p.host && p.chatURL.host == p.host,"fixed https hosts") }
// Errors
let e:[(Int,String,NusyCloudProblem?)]=[(200,"",nil),(401,"",.badKey),(402,"",.noCredit),(404,"",.model),(429,"",.busy),(429,#"{"code":"insufficient_quota"}"#,.noCredit),(400,"Your credit balance is too low",.noCredit),(400,"x",.rejected),(529,"",.server)]
for (s,t,w) in e { check(NusyCloudProblem.from(status:s,body:d(t)) == w,"status \(s)") }
check(NusyCloudConversation.models(d(#"{"data":[{"id":"gpt-old","created":1},{"id":"gpt-6-luna","created":9},{"id":"gpt-audio","created":10},{"id":"text-embedding-3","created":2}]}"#),provider:.openai) == ["gpt-6-luna","gpt-old"],"chat models, newest first")
// Looking things up
func types(_ b:[String:Any])->[String] { (b["tools"] as! [[String:Any]]).map { ($0["type"] as? String) ?? "client" } }
var w=chat(.anthropic);check(!types(w.body(plain:false)).contains("web_search_20250305"),"no search unless allowed")
w.search=true;w.country="BR";w.timezone="America/Campo_Grande"
let wt=(w.body(plain:false)["tools"] as! [[String:Any]]).last!
check(wt["type"] as? String == "web_search_20250305" && wt["max_uses"] as? Int == 3 && (wt["user_location"] as? [String:String])?["country"] == "BR","claude search, bounded")
t=try! w.receive(d(#"{"stop_reason":"end_turn","usage":{"input_tokens":1,"output_tokens":1,"server_tool_use":{"web_search_requests":1}},"content":[{"type":"text","text":"Vou procurar."},{"type":"server_tool_use","id":"s","name":"web_search","input":{"query":"dolar"}},{"type":"web_search_tool_result","tool_use_id":"s","content":[{"type":"web_search_result","url":"https://www.bcb.gov.br/x","title":"BC"}]},{"type":"text","text":"O dólar está em "},{"type":"text","text":"R$ 5,10.","citations":[{"type":"web_search_result_location","url":"https://g1.globo.com/a"}]}]}"#))
check(t.text == "O dólar está em R$ 5,10." && t.searches == 1 && t.calls.isEmpty && t.sources.map(\.host) == ["g1.globo.com"],"claude answer without the preamble, cited")
var pz=chat(.anthropic);pz.search=true;check(try! pz.receive(d(#"{"stop_reason":"pause_turn","content":[{"type":"server_tool_use","id":"s","name":"web_search","input":{}}]}"#)).paused && pz.items.count == 2,"pause goes on as it was")
t=try! w.receive(d(#"{"stop_reason":"end_turn","content":[{"type":"web_search_tool_result","tool_use_id":"s","content":{"type":"web_search_tool_result_error","error_code":"unavailable"}},{"type":"text","text":"Não consegui."}]}"#))
check(t.text == "Não consegui." && t.sources.isEmpty,"search error inside a good answer")
var ow=chat(.openai);ow.search=true;check(types(ow.body(plain:false)).contains("web_search"),"openai search")
t=try! ow.receive(d(#"{"status":"completed","output":[{"type":"web_search_call","id":"w","action":{"type":"search"}},{"type":"message","content":[{"type":"output_text","text":"Foi Deodoro.","annotations":[{"type":"url_citation","url":"https://pt.wikipedia.org/wiki/X"}]}]}]}"#))
check(t.text == "Foi Deodoro." && t.searches == 1 && t.sources.first?.host == "pt.wikipedia.org","openai cited")
var kw=chat(.deepseek);kw.search=true
check(!types(kw.body(plain:false)).contains("deepseek_web_search") && (kw.body(plain:false)["tools"] as! [[String:Any]]).contains { (($0["function"] as? [String:Any])?["name"] as? String) == "web_search" },"deepseek never mixes its search with other tools")
check(types(NusyCloudConversation.searchBody("x")) == ["deepseek_web_search"],"deepseek search alone")
let sa=NusyCloudConversation.searchAnswer(d(#"{"usage":{"prompt_tokens":6,"completion_tokens":3},"choices":[{"message":{"content":"Resultado.","annotations":[{"type":"url_citation","url_citation":{"url":"https://a.com/1"}},{"type":"url_citation","url_citation":{"url":"javascript:alert(1)"}}]}}]}"#))
check(sa?.text == "Resultado." && sa?.input == 6 && sa?.output == 3 && sa?.sources.map(\.host) == ["a.com"],"deepseek search answer, only web links")
check(NusyCloudProblem.from(status:400,body:d("web_search is not enabled for this organization")) == .noSearch,"search off on the account")
check(NusySource.few([NusySource("https://www.a.com/1")!,NusySource("https://a.com/2")!,NusySource("https://b.com")!]).map(\.host) == ["a.com","b.com"],"one source per site")
for c in [w.body(plain:false),ow.body(plain:false),kw.body(plain:false),NusyCloudConversation.searchBody("x")] { check(JSONSerialization.isValidJSONObject(c),"valid json") }
// Written as it goes, put back together the same
func stream(_ p:NusyCloudProvider,_ lines:[String])->NusyCloudStream { var s=NusyCloudStream(provider:p);for l in lines { s.feed("event: x");s.feed("data: "+l);s.feed("") };return s }
let sse=[#"{"type":"message_start","message":{"id":"m","role":"assistant","usage":{"input_tokens":10,"output_tokens":1}}}"#,#"{"type":"ping"}"#,
 #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}"#,#"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hm"}}"#,#"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"sig=="}}"#,#"{"type":"content_block_stop","index":0}"#,
 #"{"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}"#,#"{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Vou ver."}}"#,
 #"{"type":"content_block_start","index":2,"content_block":{"type":"server_tool_use","id":"s","name":"web_search","input":{}}}"#,#"{"type":"content_block_delta","index":2,"delta":{"type":"input_json_delta","partial_json":"{\"query\":"}}"#,#"{"type":"content_block_delta","index":2,"delta":{"type":"input_json_delta","partial_json":"\"dolar\"}"}}"#,#"{"type":"content_block_stop","index":2}"#,
 #"{"type":"content_block_start","index":3,"content_block":{"type":"web_search_tool_result","tool_use_id":"s","content":[{"type":"web_search_result","url":"https://x.com"}]}}"#,#"{"type":"content_block_stop","index":3}"#,
 #"{"type":"content_block_start","index":4,"content_block":{"type":"text","text":""}}"#,#"{"type":"content_block_delta","index":4,"delta":{"type":"citations_delta","citation":{"type":"web_search_result_location","url":"https://g1.globo.com/a"}}}"#,#"{"type":"content_block_delta","index":4,"delta":{"type":"text_delta","text":"O dólar "}}"#]
var st=stream(.anthropic,sse)
check(st.visible == "O dólar " && !st.ended && (try? st.result()) == nil,"only the answer shows, and not until it ends does it count: \(st.visible ?? "nil")")
check(stream(.anthropic,Array(sse.prefix(9))).visible == nil,"searching, nothing shows")
for l in [#"{"type":"content_block_delta","index":4,"delta":{"type":"text_delta","text":"subiu."}}"#,#"{"type":"content_block_stop","index":4}"#,#"{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":9,"server_tool_use":{"web_search_requests":1}}}"#,#"{"type":"message_stop"}"#] { st.feed("data: "+l) }
var sc=chat(.anthropic);let sw=try! sc.receive(try! st.result())
check(sw.text == "O dólar subiu." && sw.sources.map(\.host) == ["g1.globo.com"] && sw.searches == 1 && sw.tokens == 19,"same as whole \(sw)")
let kept=sc.items.last?["content"] as? [[String:Any]]
check(kept?.first?["signature"] as? String == "sig==" && kept?.first?["thinking"] as? String == "hm" && (kept?[2]["input"] as? [String:String])?["query"] == "dolar","kept exactly for the next turn")
check((try? stream(.anthropic,[sse[0],#"{"type":"content_block_start","index":0,"content_block":{"type":"tool_use","id":"t","name":"move_files","input":{}}}"#,#"{"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta","partial_json":"{\"ids\":\"f1\",\"to"}}"#,#"{"type":"content_block_stop","index":0}"#,#"{"type":"message_stop"}"#]).result()) == nil,"a cut call never runs")
check(stream(.anthropic,[#"{"type":"error","error":{"type":"overloaded_error"}}"#]).failed == .busy,"busy midway")
let os=stream(.openai,[#"{"type":"response.output_item.added","item":{"type":"message"}}"#,#"{"type":"response.output_text.delta","delta":"Foi "}"#,#"{"type":"response.output_text.delta","delta":"Deodoro."}"#,#"{"type":"response.completed","response":{"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"Foi Deodoro."}]}]}}"#])
check(os.visible == "Foi Deodoro." && (try! chatText(.openai,os)) == "Foi Deodoro.","openai as it writes")
func chatText(_ p:NusyCloudProvider,_ s:NusyCloudStream) throws -> String { var c=chat(p);return try c.receive(try s.result()).text }
print("PASS: request shapes, tool loops, refusals, cut answers and errors")
'''
with tempfile.TemporaryDirectory(prefix='nusy-cloud-') as tmp:
 p=Path(tmp)/'main.swift';p.write_text(code);exe=Path(tmp)/'t'
 subprocess.run(['swiftc','-swift-version','5',str(root/'NusyAIPlan.swift'),str(root/'NusyCloudWire.swift'),str(root/'NusyCloudStream.swift'),str(p),'-o',str(exe)],check=True);subprocess.run([str(exe)],check=True)
