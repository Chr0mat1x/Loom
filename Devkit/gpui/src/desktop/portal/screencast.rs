use std::collections::HashMap;
use zbus::{message::Message, zvariant::Value};

pub const INTERFACE: &str = "org.freedesktop.portal.ScreenCast";
const BODY_LIMIT: usize = 4 << 10;
const KNOWN: u32 = 1 | 2 | 4;

pub fn read(message: &Message) -> Option<u32> {
    let body = message.body();
    if body.data().len() > BODY_LIMIT {
        return None;
    }
    let fields: HashMap<&str, Value> = body.deserialize().ok()?;
    let Value::U32(types) = fields.get("types")? else {
        return None;
    };
    let types = *types & KNOWN;
    (types != 0).then_some(types)
}

#[cfg(test)]
mod tests {
    use super::{BODY_LIMIT, INTERFACE, read};
    use std::collections::HashMap;
    use zbus::{message::Message, zvariant::Value};

    fn types(values: &[(&str, Value<'_>)]) -> Option<u32> {
        let fields: HashMap<_, _> = values.iter().map(|(key, value)| (*key, value)).collect();
        let request = Message::method_call(super::super::PATH, "AvailableSourceTypes").ok()?.interface(INTERFACE).ok()?.build(&()).ok()?;
        let reply = Message::method_return(&request.header()).ok()?.build(&fields).ok()?;
        read(&reply)
    }

    #[test]
    fn types_keep_the_kinds_a_person_can_share() {
        for mask in 1..=7u32 {
            assert_eq!(types(&[("types", Value::U32(mask))]), Some(mask));
        }
        assert_eq!(types(&[("types", Value::U32(0x0f)), ("extension", Value::Bool(true))]), Some(7));
        assert_eq!(types(&[("types", Value::U32(1 << 8)), ("types", Value::U32(2))]), Some(2));
    }

    #[test]
    fn unknown_or_invalid_types_are_none() {
        assert_eq!(types(&[]), None);
        assert_eq!(types(&[("types", Value::U32(0))]), None);
        assert_eq!(types(&[("types", Value::U32(8))]), None);
        assert_eq!(types(&[("types", Value::I32(3))]), None);
        assert_eq!(types(&[("types", Value::from("monitor"))]), None);
        assert_eq!(types(&[("types", Value::from("a".repeat(BODY_LIMIT)))]), None);
    }
}
