# TODO — entrega final do TP3 (17/12/2026)

Estado a 04/12/2026: experiências todas corridas e validadas, resultados e gráficos em `resultados/`, capturas do Grafana em `resultados/capturas/`, relatório completo em `doc/relatorio.pdf` (14 páginas), testes isolados 27/27. O que falta é isto:

## 1. Vídeo (5 a 10 min)

- [ ] Gravar seguindo o guião `doc/guiao_video.md` (~8 min, 6 partes, oradores A/B/C). A topologia tem de estar a correr na VM (ver "Antes de gravar" no guião).
- [ ] Publicar no YouTube ("não listado") ou no Vimeo.
- [ ] Pôr o link no resumo do relatório: `doc/relatorio.tex`, linha com `\pend{link do YouTube/Vimeo}`.
- [ ] Recompilar: `cd doc && latexmk -pdf relatorio.tex`. Depois disto o PDF não deve ter nada a vermelho.
- [ ] Na VM, apagar as execuções da demonstração: `sudo rm -rf resultados/*_demo_*`.

## 2. `CONTRIBUICOES.md`

- [ ] Conta GitHub do João Afonso.
- [ ] Autor (ou autores) do trabalho de 04/12, que ainda não tem commit.
- [ ] Tabela "Por membro": o que cada um fez, incluindo o que não aparece nos commits (testes na VM, revisão, relatório, vídeo).
- [ ] Nota "Ferramentas de apoio" (uso de assistente de IA): confirmar com as regras da UC e decidir se fica e como.

## 3. Revisão do relatório pelo grupo

- [ ] Ler `doc/relatorio.pdf` do princípio ao fim. Números e figuras já foram conferidos com `resultados/agregado_*.csv`.
- [ ] Confirmar que a tabela das metas e o texto do E1 dizem o que queremos defender: sem QoS, o `misto` ainda cumpre as metas à justa (97,6 ms < 150 ms); a diferença decisiva está no ataque e na margem de atraso.
- [ ] Limite: 10 a 15 páginas (está em 14; o link do vídeo não muda isto).

## 4. Entrega

- [ ] Confirmar o formato da submissão (plataforma, PDF e/ou links) e submeter até 17/12: relatório, link do repositório e link do vídeo.
