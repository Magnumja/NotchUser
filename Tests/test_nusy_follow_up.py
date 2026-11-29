#!/usr/bin/env python3
"""What is taken without the name right after an answer, and what is left alone."""
from pathlib import Path
import subprocess, tempfile
root = Path(__file__).resolve().parents[1]
code = r'''import Foundation
var bad = 0
for t in ["e amanhã?", "e em São Paulo", "qual a capital da França", "quem ganhou o jogo ontem", "toca a próxima música", "me traz os outros", "traz os outros", "sim", "confirma", "cancela", "desfaz", "obrigado", "que horas são", "agora toca Queen", "e o dólar", "abre a pasta Downloads", "mas quanto custa isso", "explica melhor", "what about tomorrow", "e quem foi o segundo"] where !NusyFollowUp.continues(t) { bad += 1; print("FAIL should go on:", t) }
for t in ["então eu falei pra ela que não dava", "gente olha isso aqui", "mãe, já vou", "tá bom amor depois a gente vê", "nossa que legal", "ele é muito engraçado", "hahaha", "oi tudo bem com você", "eu acho que sim porque ontem ele me disse", "bom dia", "a música é boa", "e aí cara", "", "hoje vamos falar de carros antigos", "não sei", "esse filme é ótimo", "e ele falou que ia chegar mais tarde porque o trânsito estava ruim demais hoje cedo"] where NusyFollowUp.continues(t) { bad += 1; print("FAIL should be left alone:", t) }
if bad > 0 { exit(1) }
print("PASS: questions and requests go on, talk is left alone")
'''
with tempfile.TemporaryDirectory(prefix='follow-') as tmp:
    p = Path(tmp) / 'main.swift'; p.write_text(code); exe = Path(tmp) / 't'
    subprocess.run(['swiftc', str(root/'NusyFollowUp.swift'), str(p), '-o', str(exe)], check=True); subprocess.run([str(exe)], check=True)
