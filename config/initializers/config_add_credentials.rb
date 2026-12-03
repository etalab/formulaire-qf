Settings.add_source!({credentials: Rails.application.credentials.to_h}.deep_stringify_keys)
Settings.reload!
