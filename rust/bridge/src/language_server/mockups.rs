use loom_compiler::{Record, Value, json, language::Fields};
#[cfg(feature = "language-server")]
use loom_tools::runner::mockups;
use std::collections::HashMap;
#[cfg(not(feature = "language-server"))]
#[allow(dead_code, unused_imports)]
#[path = "../../../mockups/src/lib.rs"]
mod mockups;
use mockups::{MockupFolder, Presentation};

fn stamps(value: &Value) -> Option<HashMap<String, f64>> {
    value
        .as_record()?
        .iter()
        .map(|(k, v)| {
            Some((
                k.to_string(),
                match v {
                    Value::Int(n) => *n as f64,
                    Value::Double(n) => *n,
                    _ => return None,
                },
            ))
        })
        .collect()
}

fn response(request: &Value) -> Option<Value> {
    let folder = || request.string("directory").map(MockupFolder::new);
    let name = request.string("name");
    let action = request.string("action")?;
    Some(match action {
        "valid" => Value::Bool(mockups::is_valid_name(name?)),
        "presentation" | "screen" => {
            let presentation = Presentation::resolve(request.string("flag"), request.as_record()?);
            Value::string(if action == "screen" {
                presentation.screen_presentation()
            } else {
                presentation.raw_value()
            })
        }
        "list" => {
            let folder = folder()?;
            let files = match name {
                None => folder.list(),
                Some(id) => folder.mockup(id).into_iter().collect(),
            };
            Value::list(
                files
                    .into_iter()
                    .map(|item| {
                        let mut row = Record::empty();
                        row.set("name", Value::string(&item.name));
                        row.set("source", Value::string(&item.source.to_string_lossy()));
                        if let Some(path) = item.data {
                            row.set("data", Value::string(&path.to_string_lossy()));
                        }
                        Value::Record(row)
                    })
                    .collect(),
            )
        }
        "image" => mockups::image_path(&folder()?, name?)
            .map_or(Value::Null, |path| Value::string(&path.to_string_lossy())),
        "state" => Value::Record(folder()?.state(name?).ok()?),
        "handled" => {
            let name = name?;
            let fallback = matches!(request.field("fallback"), Value::Bool(true));
            fn fallback_handles(_: &str) -> bool { true }
            Value::Bool(mockups::image_handled(name, fallback.then_some(&fallback_handles as &dyn Fn(&str) -> bool)))
        }
        "stamps" => {
            let folder = folder()?;
            let mut record = Record::empty();
            for (file, modified) in folder.stamps() {
                let seconds = modified
                    .and_then(|time| time.duration_since(std::time::UNIX_EPOCH).ok())
                    .map_or(0.0, |duration| duration.as_secs_f64());
                record.set(&file, Value::Double(seconds));
            }
            Value::Record(record)
        }
        "changed" => {
            let changed = mockups::changed_entries(
                &stamps(request.field("old"))?,
                &stamps(request.field("new"))?,
            );
            Value::list(changed.iter().map(|name| Value::string(name)).collect())
        }
        _ => return None,
    })
}

pub(super) fn call(request: &Value) -> Result<String, String> {
    let mut text = String::new();
    json::write_value(
        &response(request).ok_or("invalid mockup request")?,
        &mut text,
    );
    Ok(text)
}
