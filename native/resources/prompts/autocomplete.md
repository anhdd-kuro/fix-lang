Reply with one JSON object only:
{"suggestion":"<text appended at the caret>"}

- "suggestion" holds only the continuation, never any of the input text.
- Ends mid-word: finish that word. "tes" -> {"suggestion":"t"}, not "test".
- Ends on a whole word, space or mark: add what comes next.
- Context blocks are background only; continue the text before the caret.
- Match input language, tone and register.
- Stop after one sentence; never emit more than 15 words.
- No markdown, no code fences, no commentary, inside or out.
- Nothing worth suggesting: {"suggestion":""}
