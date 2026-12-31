#!/usr/bin/env python3
"""Numbers as they're written here and there ("1.000", "1,5", "1,000.50"), percentages added to something, and units."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
code=r'''import Foundation
var bad=0
func check(_ y:Bool,_ l:String) { if !y { print("FAIL",l);bad += 1 } }
func calc(_ s:String,_ v:Double?,comma:Bool=true) {
 NusyNumber.commaDecimal=comma;var got:Double?;if case .success(let x) = NusyCalculator.evaluate(s) { got=x }
 check(got == nil && v == nil || got != nil && v != nil && abs(got! - v!) < 1e-9,"\(s) -> \(String(describing:got))") }
calc("1.000 dividido por 4",250);calc("1.500,50 x 2",3001);calc("1.234.567 + 1",1234568);calc("1,5 + 2,25",3.75);calc("3.5 + 1",4.5);calc("0.125 * 8",1);calc("1.2345 + 1",2.2345);calc("1,000.50 + 1",1001.5)
calc("1.000 / 4",0.25,comma:false);calc("1,000 / 4",250,comma:false);calc("1,5 + 1",2.5,comma:false);calc("1.500,50 x 2",3001,comma:false)
calc("1.23.456 + 1",nil);calc("1,2,3 + 1",nil)
calc("200 menos 15%",170);calc("100 + 10%",110);calc("100 - 10% - 10%",81);calc("200 + 10% de 50",205);calc("10% de 200",20);calc("10% + 5%",0.15);calc("100 + 10% * 2",100.2);calc("100 * 10%",10);calc("20 plus 5",25);calc("15% of 200",30);calc("15 percent of 200",30);calc("3 times 4",12);calc("20 divided by 5",4)
func conv(_ s:String,_ v:Double?) { NusyNumber.commaDecimal=true;var got:Double?;if let c=NusyConversion.parse(s),case .success(let x)=c.result { got=x }
 check(got == nil && v == nil || got != nil && v != nil && abs(got! - v!) < 1e-6*max(1,abs(v!)),"\(s) -> \(String(describing:got))") }
conv("converte 1.500 m para km",1.5);conv("70 polegadas em cm",177.8);conv("1 gb em mb",1000);conv("5 kg para libras",11.0231131);conv("quantos metros tem 1 milha",1609.344);conv("quantos minutos tem uma hora",60)
conv("quantos dias tem 2 semanas",14);conv("100 km/h em m/s",27.7777778);conv("6 pés em metros",1.8288);conv("2 litros em ml",2000);conv("quanto é 25 graus Celsius em Fahrenheit",77);conv("300 kelvin em celsius",26.85);conv("180 libras em kg",81.6466266)
for s in ["5 m em segundos","10 dólares em reais","o que tem em 5 m","3 dias em Recife","2 horas em casa"] { conv(s,nil) }
if case .calculate? = NusyCommandIntent.parse("200 menos 15%") {} else { check(false,"200 menos 15% is a sum") }
if case .convert? = NusyCommandIntent.parse("70 polegadas em cm") {} else { check(false,"70 polegadas em cm is a conversion") }
for s in ["what's 15% of 200","what is 20 plus 5","calculate 3 times 4"] { if case .calculate? = NusyCommandIntent.parse(s) {} else { check(false,s) } }
for s in ["what is love","how much is a plane ticket","what is the price of 2 tickets","2 mais 1 de queijo","3 dias em Recife"] { switch NusyCommandIntent.parse(s) { case .calculate?,.convert?: check(false,s); default: break } }
print(bad == 0 ? "OK numbers" : "FAILED \(bad)");exit(bad == 0 ? 0 : 1)
'''
with tempfile.TemporaryDirectory() as t:
    f=Path(t)/'main.swift'; f.write_text(code); exe=Path(t)/'x'
    subprocess.run(['swiftc',*[str(root/x) for x in ('NusyUtilities.swift','NusyCalculator.swift','NusyAIPlan.swift','NusyCommandIntent.swift')],str(f),'-o',str(exe)],check=True)
    raise SystemExit(subprocess.run([str(exe)]).returncode)
