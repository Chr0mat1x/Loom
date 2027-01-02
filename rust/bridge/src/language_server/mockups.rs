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
        "stamp" => mockups::image_stamp(&folder()?, name?)
            .map_or(Value::Null, |stamp| Value::string(&stamp)),
        "state" => match folder()?.state(name?) {
            Ok(record) => Value::Record(record),
            Err(error) => Value::string(&error.to_string()),
        },
        "source" => folder()?.source(name?).ok().map_or(Value::Null, |text| Value::string(&text)),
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

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::path::PathBuf;

    fn request(directory: &str, action: &str, name: Option<&str>) -> Value {
        let mut row = Record::empty();
        row.set("action", Value::string(action));
        row.set("directory", Value::string(directory));
        if let Some(name) = name {
            row.set("name", Value::string(name));
        }
        Value::Record(row)
    }

    fn fixture() -> (String, PathBuf) {
        let root = std::env::temp_dir().join(format!("loom-bridge-mockups-{}", std::process::id()));
        fs::create_dir_all(&root).unwrap();
        fs::write(root.join("thing.loom"), "name: \"thing\"\n").unwrap();
        fs::write(root.join("thing.json"), "{\"name\":\"x\"}").unwrap();
        (root.to_string_lossy().into_owned(), root)
    }

    #[test]
    fn the_bridge_builds_the_mockup_values() {
        let (directory, root) = fixture();

        let list = response(&request(&directory, "list", None)).unwrap();
        let items = list.as_list().unwrap();
        assert_eq!(items.len(), 1);
        assert_eq!(items[0].as_record().unwrap().get("name").unwrap().as_str().unwrap(), "thing");

        let source = response(&request(&directory, "source", Some("thing"))).unwrap();
        assert_eq!(source.as_str().unwrap(), "name: \"thing\"\n");

        let state = response(&request(&directory, "state", Some("thing"))).unwrap();
        assert_eq!(state.as_record().unwrap().get("name").unwrap().as_str().unwrap(), "x");

        let missing = response(&request(&directory, "state", Some("missing"))).unwrap();
        assert_eq!(missing.as_str().unwrap(), "No mockup named missing.");

        fs::write(root.join("broken.loom"), "").unwrap();
        fs::write(root.join("broken.json"), "[1]").unwrap();
        let broken = response(&request(&directory, "state", Some("broken"))).unwrap();
        assert_eq!(broken.as_str().unwrap(), "broken.json must be a JSON object.");

        let bytes = [0x89u8, 0x50, 0x4e, 0x47, 1, 2, 3, 4];
        fs::write(root.join("pic.png"), bytes).unwrap();
        let image = response(&request(&directory, "image", Some("mockup:pic.png"))).unwrap();
        assert_eq!(image.as_str().unwrap(), root.join("pic.png").to_string_lossy());

        let stamp = response(&request(&directory, "stamp", Some("mockup:pic.png"))).unwrap();
        assert!(stamp.as_str().unwrap().starts_with(&format!("{}:", bytes.len())));
        let no_stamp = response(&request(&directory, "stamp", Some("mockup:none.png"))).unwrap();
        assert_eq!(no_stamp, Value::Null);

        let stamps = response(&request(&directory, "stamps", None)).unwrap();
        assert!(stamps.as_record().unwrap().get("thing.loom").unwrap().as_double().is_some());

        fs::remove_dir_all(root).unwrap();
    }
}
