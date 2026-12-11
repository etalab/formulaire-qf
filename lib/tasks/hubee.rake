namespace :hubee do
  desc "Replay in HubEE's test environment a refused folder creation, from the details decrypted from its Sentry event (development only)"
  task :replay_folder, [:path] => :environment do |_task, args|
    abort "hubee:replay_folder runs in development only, against HubEE's test environment" unless Rails.env.development?

    request_body = JSON.parse(File.read(args[:path])).fetch("request_body")
    session = HubEE::Api.session
    response = session.create_folder(folder: FolderMapper.denormalize(request_body))
    puts "HubEE answered #{response.code}: #{response.body.to_json}"
  ensure
    if response&.success?
      folder_id = response.body["id"]
      deletion = session.delete_folder(folder_id:)
      abort "HubEE did not delete folder #{folder_id} (#{deletion.code}): delete it by hand" unless deletion.success?
    end
  end
end
