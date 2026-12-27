The screenshot renderer uses a subset of [Noto Sans JP](https://github.com/google/fonts/tree/main/ofl/notosansjp)
for the Japanese characters in the Timeago example. The font is distributed under the [SIL Open Font License](OFL.txt).

To refresh the subset, download `NotoSansJP[wght].ttf` from that directory as `NotoSansJP.ttf` and run
`pyftsubset NotoSansJP.ttf --text=時間後 --output-file=NotoSansJP-subset.ttf --name-IDs='*'` with FontTools.
