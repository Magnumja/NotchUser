#!/usr/bin/env python3
from pathlib import Path
import subprocess
import sys
import tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
var failures = 0
func check(_ yes: Bool, _ name: String) { if !yes { print("FAIL: " + name); failures += 1 } }
for text in ["dá play no Spotify", "dar play no Spotify", "play no Spotify", "pode dar o play no Spotify, por favor?", "Nusy, retoma no Spotify"] {
 check(NusyCommandIntent.parse(text) == .spotifyPlay, "Spotify: " + text)
}
check(NusyCommandIntent.parse("abre o spotify e pesquisa no youtube lofi") == .unsupported, "another service named: ask, don't search Spotify")
check(NusyCommandIntent.parse("abre o google e pesquisa no youtube gatos") == .unsupported, "another service named after Google")
check(NusyCommandIntent.parse("abre o spotify e pesquisa jazz no spotify") == .spotifySearch("jazz"), "Spotify named twice")
check(NusyCommandIntent.parse("abre o google e pesquisa receita") == .webSearch("receita"), "Google search still works")
for (text, name) in [("abrir o app Safari", "Safari"), ("abre o aplicativo Calculadora", "Calculadora"), ("poderia abrir VS Code?", "VS Code"), ("abrir X", "X")] {
 check(NusyCommandIntent.parse(text) == .openApp(name), "app: " + text)
}
for text in ["abrir o YouTube e pesquisar por aulas de violão", "pesquisar aulas de violão no YouTube", "YouTube pesquisar aulas de violão", "busca no YouTube por aulas de violão"] {
 check(NusyCommandIntent.parse(text) == .youtubeSearch("aulas de violão"), "YouTube: " + text)
}
check(NusyCommandIntent.parse("abrir YouTube") == .openYouTube, "open YouTube")
check(NusyCommandIntent.parse("abre o YouTube Music") == .youtubeMusic(nil), "open YouTube Music")
check(NusyCommandIntent.parse("toca Djavan no YouTube Music") == .youtubeMusic("Djavan"), "play on YouTube Music")
check(NusyCommandIntent.parse("play Ride on YouTube Music") == .youtubeMusic("Ride"), "play on YouTube Music, in English")
check(NusyCommandIntent.parse("pesquisa Tom Jobim no youtube music") == .youtubeMusic("Tom Jobim"), "search YouTube Music")
check(NusyCommandIntent.parse("pesquisa Tom Jobim no youtube") == .youtubeSearch("Tom Jobim"), "YouTube itself is still YouTube")
check(NusyCommandIntent.youtubeMusicURL("A&B c").absoluteString == "https://music.youtube.com/search?q=A%26B%20c", "the song's name stays inside the address")
check(NusyCommandIntent.parse("pesquise no Google por café & pão") == .webSearch("café & pão"), "Google natural location")
func mus(_ q: String, _ k: NusyCommandIntent.Music.Kind, _ o: Bool = false) -> NusyCommandIntent { .music(.init(query: q, kind: k, opens: o)) }
for (t, w) in [("quero que abra o spotfy e toque musicas do the weeknd", mus("the weeknd", .artist, true)), ("quero que abra o Spotify e toque músicas do The Weeknd", mus("The Weeknd", .artist, true)), ("Nusy, abre o spotify e toca the weeknd", mus("the weeknd", .any, true)),
 ("toca The Weeknd no Spotify", mus("The Weeknd", .any)), ("toca The Weeknd", mus("The Weeknd", .any)), ("toca Blinding Lights do The Weeknd", mus("Blinding Lights do The Weeknd", .any)), ("toca a música Blinding Lights", mus("Blinding Lights", .song)), ("toque uma música da Anitta", mus("Anitta", .artist)),
 ("quero ouvir Anitta", mus("Anitta", .any)), ("bota uma música do Djavan", mus("Djavan", .artist)), ("coloca The Weeknd no espotifai", mus("The Weeknd", .any)), ("toca o álbum After Hours", mus("After Hours", .album)), ("toca a playlist Treino", mus("Treino", .playlist)), ("põe pra tocar Coldplay no spotify", mus("Coldplay", .any)), ("dá play em Queen no Spotify", mus("Queen", .any)),
 ("você pode tocar a banda Queen", mus("Queen", .artist)), ("abrir Spotify e tocar Blinding Lights do The Weeknd", mus("Blinding Lights do The Weeknd", .any, true)), ("toca sertanejo", mus("sertanejo", .playlist)), ("play songs by The Weeknd", mus("The Weeknd", .artist))] as [(String, NusyCommandIntent)] {
 check(NusyCommandIntent.parse(t) == w, "\(t) -> \(String(describing: NusyCommandIntent.parse(t)))") }
for t in ["toca a próxima", "toca", "toca música", "toca uma música", "coloca um timer de 10 minutos", "bota o volume em 30", "toca de novo", "toca Queen no youtube", "coloca o arquivo na prateleira", "manda um email", "toca a campainha", "põe a mesa"] {
 if case .music? = NusyCommandIntent.parse(t) { check(false, "\(t) isn't a music request") } }
check(NusyCommandIntent.parse("faça uma conta de 12 vezes 8") == .calculate("12 vezes 8"), "calculate wrapper")
check(NusyCommandIntent.parse("quanto é que é 12 vezes 8?") == .calculate("12 vezes 8"), "long question prefix wins")
check(NusyCommandIntent.parse("10x10") == .calculate("10x10"), "compact multiplication")
check(NusyCommandIntent.parse("quanto é 10 dividido por 0?") == .calculate("10 dividido por 0"), "invalid calculation still routed locally")
check(NusyCommandIntent.parse("ajuda") == .help, "local help")
check(NusyCommandIntent.parse("não dá play no Spotify") == nil, "do not erase negation")
check(NusyCommandIntent.parse("abrir YouTube e pesquisar") == .unsupported, "unfinished search is not app opening")
check(NusyCommandIntent.parse("YouTube pesquisar Rock and Roll") == .youtubeSearch("Rock and Roll"), "query conjunction is data")
let youtube = NusyCommandIntent.youtubeURL("Beyoncé & café / aulas?")
check(URLComponents(url: youtube, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == "Beyoncé & café / aulas?", "encode YouTube query")
func calculation(_ text: String, _ result: Double) {
 if case .success(let value) = NusyCalculator.evaluate(text) { check(abs(value - result) < 0.000001, "calculate " + text) }
 else { check(false, "calculate " + text) }
}
check(NusyCommandIntent.parse(".5 + .5") == .calculate(".5 + .5"), "leading decimal is preserved")
calculation(".5 + .5", 1)
check(NusyCalculator.formatted(0.000000000001) != "0", "tiny results are not displayed as zero")
calculation("10x10", 100)
calculation("12 por 8", 96)
calculation("12 vezes 8", 96)
calculation("dois mais dois", 4)
calculation("vinte e cinco dividido por cinco", 5)
calculation("cento e vinte e cinco menos dez", 115)
calculation("(2 + 3) * 4", 20)
calculation("2 + 3 * 4", 14)
calculation("1,5 mais 2,25", 3.75)
calculation("15 por cento de 200", 30)
calculation("-5 + 2", -3)
calculation("10 dividido por -2", -5)
for (text, value) in [("2^10", 1024), ("2 elevado a 10", 1024), ("9 ao quadrado", 81), ("3 ao cubo", 27), ("raiz quadrada de 144", 12), ("raiz de 16 + 9", 13), ("raiz de (16+9)", 5), ("√81", 9), ("-2^2", -4), ("2^3^2", 512), ("2^-1", 0.5), ("5²", 25), ("square root of 49", 7), ("4 squared", 16)] { calculation(text, value) }
if case .failure(let why) = NusyCalculator.evaluate("raiz de -4") { check(why == .negativeRoot, "negative root says so") } else { check(false, "negative root") }
for text in ["2^10", "2 elevado a 10", "raiz quadrada de 144", "9 ao quadrado"] { check(NusyCommandIntent.parse(text) == .calculate(text), "power and root route to the calculator: " + text) }
check(NusyCommandIntent.parse("quanto é 2 elevado a 10") == .calculate("2 elevado a 10"), "quanto é with a power")
for text in ["10^400", "2^", "raiz", "√"] { if case .failure = NusyCalculator.evaluate(text) {} else { check(false, "reject " + text) } }
for text in ["10 / 0", "0 / 0", "2 +", "apagar arquivos", "1; print(1)", "2 3", "2(3)", "(2+3", String(repeating: "(", count: 100) + "1" + String(repeating: ")", count: 100)] {
 if case .failure = NusyCalculator.evaluate(text) {} else { check(false, "reject " + text) }
}
if failures > 0 { exit(1) }
print("PASS: natural requests, app names, targeted search and safe arithmetic")
'''
with tempfile.TemporaryDirectory(prefix='nusy-language-') as tmp:
    path = Path(tmp) / 'main.swift'; path.write_text(code)
    binary = Path(tmp) / 'tests'
    calculator = root / 'NusyCalculator.swift'
    if '--mutate' in sys.argv:
        calculator = Path(tmp) / 'Calculator.swift'
        calculator.write_text((root / 'NusyCalculator.swift').read_text().replace('value *= try atom(depth: depth)', 'value += try atom(depth: depth)', 1))
    subprocess.run(['swiftc', '-swift-version', '5', str(root / 'NusyAIPlan.swift'), str(root / 'NusyCommandIntent.swift'), str(root / 'NusyUtilities.swift'), str(calculator), str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
