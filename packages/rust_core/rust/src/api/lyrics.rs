use flutter_rust_bridge::frb;

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct LrcMetadataHeader {
    pub key: String,
    pub value: String,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct ParsedLyricLine {
    pub timestamp_ms: u64,
    pub raw_timestamp_tag: String,
    pub original_text: String,
    pub translated_text: Option<String>,
}

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct ParsedLyricsDocument {
    pub is_synced: bool,
    pub is_bilingual: bool,
    pub offset_ms: i64,
    pub headers: Vec<LrcMetadataHeader>,
    pub lines: Vec<ParsedLyricLine>,
}

fn parse_single_timestamp_tag(tag_inner: &str) -> Option<u64> {
    let (min_str, rest) = tag_inner.split_once(':')?;
    let minutes: u64 = min_str.trim().parse().ok()?;

    let (sec_str, frac_str) = if let Some(pair) = rest.split_once('.') {
        pair
    } else if let Some(pair) = rest.split_once(':') {
        pair
    } else {
        (rest, "0")
    };

    let seconds: u64 = sec_str.trim().parse().ok()?;
    let frac_trimmed = frac_str.trim();
    let millis: u64 = match frac_trimmed.len() {
        0 => 0,
        1 => frac_trimmed.parse::<u64>().ok()? * 100,
        2 => frac_trimmed.parse::<u64>().ok()? * 10,
        3 => frac_trimmed.parse::<u64>().ok()?,
        _ => frac_trimmed[..3].parse::<u64>().ok()?,
    };

    Some(minutes * 60_000 + seconds * 1_000 + millis)
}

pub fn format_timestamp_tag(timestamp_ms: u64) -> String {
    let total_seconds = timestamp_ms / 1000;
    let minutes = total_seconds / 60;
    let seconds = total_seconds % 60;
    let centis = (timestamp_ms % 1000) / 10;
    format!("[{:02}:{:02}.{:02}]", minutes, seconds, centis)
}

fn strip_inline_word_tags(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let chars: Vec<char> = text.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        if chars[i] == '<' {
            if let Some(end_offset) = chars[i..].iter().position(|&c| c == '>') {
                let inside: String = chars[i + 1..i + end_offset].iter().collect();
                if parse_single_timestamp_tag(&inside).is_some() {
                    i += end_offset + 1;
                    continue;
                }
            }
        }
        out.push(chars[i]);
        i += 1;
    }
    out.trim().to_string()
}

/// Parses an LRC or plain-text lyrics string into a structured [ParsedLyricsDocument].
/// Automatically merges same-timestamp consecutive lines (`[mm:ss.xx] 原文\n[mm:ss.xx] 译文`)
/// or `[tr:...]` lines into bilingual `(original_text, translated_text)` pairs.
#[frb(sync)]
pub fn parse_lrc_document(raw_lrc: String) -> ParsedLyricsDocument {
    let normalized = raw_lrc.replace("\r\n", "\n").replace('\r', "\n");
    let mut headers = Vec::new();
    let mut offset_ms: i64 = 0;
    let mut raw_timed_entries: Vec<(usize, u64, String)> = Vec::new();
    let mut plain_lines: Vec<String> = Vec::new();
    let mut order_counter: usize = 0;

    for raw_line in normalized.lines() {
        let line = raw_line.trim();
        if line.is_empty() {
            continue;
        }

        // Check for [tr:...] translation line belonging to the previous timed entry
        if line.len() > 5
            && (line.starts_with("[tr:") || line.starts_with("[TR:"))
            && line.ends_with(']')
        {
            let tr_body = line[4..line.len() - 1].trim().to_string();
            if let Some(last) = raw_timed_entries.last() {
                order_counter += 1;
                raw_timed_entries.push((order_counter, last.1, tr_body));
            }
            continue;
        }

        // Extract one or more leading [mm:ss.xx] tags
        let mut rest = line;
        let mut timestamps = Vec::new();
        while rest.starts_with('[') {
            let Some(close_idx) = rest.find(']') else {
                break;
            };
            let inside = &rest[1..close_idx];
            if let Some(ts) = parse_single_timestamp_tag(inside) {
                timestamps.push(ts);
                rest = &rest[close_idx + 1..];
            } else {
                break;
            }
        }

        if !timestamps.is_empty() {
            let cleaned_text = strip_inline_word_tags(rest);
            for ts in timestamps {
                order_counter += 1;
                raw_timed_entries.push((order_counter, ts, cleaned_text.clone()));
            }
            continue;
        }

        // Check for metadata header [key:value]
        if line.starts_with('[') && line.ends_with(']') {
            let inner = &line[1..line.len() - 1];
            if let Some((k, v)) = inner.split_once(':') {
                let key = k.trim().to_lowercase();
                let val = v.trim().to_string();
                if key == "offset" {
                    if let Ok(parsed_offset) = val.parse::<i64>() {
                        offset_ms = parsed_offset;
                    }
                }
                headers.push(LrcMetadataHeader { key, value: val });
                continue;
            }
        }

        plain_lines.push(line.to_string());
    }

    if raw_timed_entries.is_empty() {
        let lines = plain_lines
            .into_iter()
            .enumerate()
            .map(|(idx, text)| ParsedLyricLine {
                timestamp_ms: (idx as u64) * 3000,
                raw_timestamp_tag: String::new(),
                original_text: text,
                translated_text: None,
            })
            .collect();
        return ParsedLyricsDocument {
            is_synced: false,
            is_bilingual: false,
            offset_ms,
            headers,
            lines,
        };
    }

    // Stable sort by timestamp_ms, preserving file appearance order for identical timestamps
    raw_timed_entries.sort_by(|a, b| a.1.cmp(&b.1).then_with(|| a.0.cmp(&b.0)));

    let mut merged_lines: Vec<ParsedLyricLine> = Vec::new();
    let mut is_bilingual = false;

    for (_, ts, text) in raw_timed_entries {
        if let Some(last) = merged_lines.last_mut() {
            if last.timestamp_ms == ts && last.translated_text.is_none() {
                if !text.is_empty() && !last.original_text.is_empty() && last.original_text != text
                {
                    last.translated_text = Some(text);
                    is_bilingual = true;
                    continue;
                } else if last.original_text.is_empty() && !text.is_empty() {
                    last.original_text = text;
                    continue;
                } else if text.is_empty() {
                    continue;
                }
            }
        }

        merged_lines.push(ParsedLyricLine {
            timestamp_ms: ts,
            raw_timestamp_tag: format_timestamp_tag(ts),
            original_text: text,
            translated_text: None,
        });
    }

    ParsedLyricsDocument {
        is_synced: true,
        is_bilingual,
        offset_ms,
        headers,
        lines: merged_lines,
    }
}

/// Finds the active 0-based lyric line index at [position_ms] (accounting for [offset_ms]).
/// Returns `-1` when playback position precedes the first timestamped line.
#[frb(sync)]
pub fn find_active_lyric_index(
    lines: Vec<ParsedLyricLine>,
    position_ms: u64,
    offset_ms: i64,
) -> i32 {
    if lines.is_empty() {
        return -1;
    }
    let adjusted_pos = (position_ms as i64).saturating_add(offset_ms).max(0) as u64;
    let mut active: i32 = -1;
    for (idx, line) in lines.iter().enumerate() {
        if line.timestamp_ms <= adjusted_pos {
            active = idx as i32;
        } else {
            break;
        }
    }
    active
}

/// Formats structured headers and bilingual lyric lines into standard same-timestamp
/// dual-line LRC format (`[mm:ss.xx] 原文\n[mm:ss.xx] 译文`).
#[frb(sync)]
pub fn format_bilingual_lrc(
    headers: Vec<LrcMetadataHeader>,
    lines: Vec<ParsedLyricLine>,
) -> String {
    let mut out = String::new();
    for h in &headers {
        out.push_str(&format!("[{}:{}]\n", h.key, h.value));
    }
    for line in &lines {
        let tag = if line.raw_timestamp_tag.is_empty() {
            format_timestamp_tag(line.timestamp_ms)
        } else {
            line.raw_timestamp_tag.clone()
        };
        out.push_str(&format!("{}{}\n", tag, line.original_text));
        if let Some(ref tr) = line.translated_text {
            let trimmed_tr = tr.trim();
            if !trimmed_tr.is_empty() {
                out.push_str(&format!("{}{}\n", tag, trimmed_tr));
            }
        }
    }
    out
}

/// Extracts only the non-empty original lyric lines (stripped of timestamps and metadata headers)
/// in strict line order for batch translation requests.
#[frb(sync)]
pub fn extract_translatable_lyric_lines(raw_lrc: String) -> Vec<String> {
    let doc = parse_lrc_document(raw_lrc);
    doc.lines
        .into_iter()
        .filter_map(|line| {
            let trimmed = line.original_text.trim().to_string();
            if trimmed.is_empty() {
                None
            } else {
                Some(trimmed)
            }
        })
        .collect()
}

/// Aligns translated text lines back onto the original LRC timestamps in strict index order
/// and produces a standard same-timestamp dual-line bilingual LRC string:
/// `[mm:ss.xx] 原文\n[mm:ss.xx] 译文`.
#[frb(sync)]
pub fn merge_translated_lines_into_lrc(
    raw_lrc: String,
    translated_lines: Vec<String>,
) -> String {
    let mut doc = parse_lrc_document(raw_lrc);
    let mut tr_iter = translated_lines.into_iter();

    for line in &mut doc.lines {
        if !line.original_text.trim().is_empty() {
            if let Some(tr) = tr_iter.next() {
                let cleaned_tr = tr.trim().to_string();
                if !cleaned_tr.is_empty() && cleaned_tr != line.original_text.trim() {
                    line.translated_text = Some(cleaned_tr);
                }
            }
        }
    }

    format_bilingual_lrc(doc.headers, doc.lines)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_and_format_bilingual_lrc() {
        let sample = "\
[ti:Horizon Drift]
[ar:Liquid Studio]
[offset:100]
[00:12.34]Morning light reflects across the quiet river
[00:12.34]晨光映照在宁静的河面上
[00:18.50]Silver waves move gently through the mist
[00:18.50]银色波浪在薄雾中轻轻涌动
";

        let doc = parse_lrc_document(sample.to_string());
        assert!(doc.is_synced);
        assert!(doc.is_bilingual);
        assert_eq!(doc.offset_ms, 100);
        assert_eq!(doc.headers.len(), 3);
        assert_eq!(doc.lines.len(), 2);

        assert_eq!(doc.lines[0].timestamp_ms, 12_340);
        assert_eq!(
            doc.lines[0].original_text,
            "Morning light reflects across the quiet river"
        );
        assert_eq!(
            doc.lines[0].translated_text.as_deref(),
            Some("晨光映照在宁静的河面上")
        );

        assert_eq!(find_active_lyric_index(doc.lines.clone(), 5_000, 0), -1);
        assert_eq!(find_active_lyric_index(doc.lines.clone(), 12_340, 0), 0);
        assert_eq!(find_active_lyric_index(doc.lines.clone(), 19_000, 0), 1);

        let serialized = format_bilingual_lrc(doc.headers, doc.lines);
        assert!(serialized.contains("[00:12.34]Morning light reflects"));
        assert!(serialized.contains("[00:12.34]晨光映照在宁静的河面上"));
    }

    #[test]
    fn test_extract_and_merge_translated_lines() {
        let raw = "\
[ti:Crystal Echo]
[00:05.00]
[00:10.50]Sound waves travel through the open valley
[00:15.20]Digital glass glows under the starlight
";
        let lines = extract_translatable_lyric_lines(raw.to_string());
        assert_eq!(
            lines,
            vec![
                "Sound waves travel through the open valley".to_string(),
                "Digital glass glows under the starlight".to_string()
            ]
        );

        let merged = merge_translated_lines_into_lrc(
            raw.to_string(),
            vec![
                "声波穿过开阔的山谷".to_string(),
                "数字玻璃在星光下闪耀".to_string(),
            ],
        );
        assert!(merged.contains("[00:10.50]Sound waves travel through the open valley\n[00:10.50]声波穿过开阔的山谷"));
        assert!(merged.contains("[00:15.20]Digital glass glows under the starlight\n[00:15.20]数字玻璃在星光下闪耀"));
    }
}
