namespace :wordpress do
  # What becomes of the downloads a task has just queued. Solid Queue keeps them
  # in the database for the app to pick up. The async adapter, which development
  # uses, runs them on threads of this process, so they die with the task, and
  # bin/jobs cannot help: development has no Solid Queue tables.
  downloads_note = lambda do
    if ActiveJob::Base.queue_adapter.is_a?(ActiveJob::QueueAdapters::AsyncAdapter)
      <<~NOTE.indent(2)
        Development runs jobs inside the process that queued them, so these
        downloads stop when this task exits. Start the server and upload the
        export at /admin/imports/new to download the images.
      NOTE
    else
      "  Check progress with `bin/rails wordpress:media_status`."
    end
  end

  desc "Import a WordPress WXR export: rake wordpress:import[path/to/export.xml]"
  task :import, [ :path ] => :environment do |_task, args|
    path = args[:path] or abort "usage: rake wordpress:import[path/to/export.xml]"
    abort "no such file: #{path}" unless File.exist?(path)

    puts "Importing #{path}"
    puts "  storage backend: #{KantanPress::Config.storage_backend}"
    puts "  media base URL:  #{KantanPress::Config.media_base_url.inspect}"

    if KantanPress::Config.media_base_url.blank?
      abort "KANTAN_MEDIA_BASE_URL is not set — image URLs in post content would be rewritten to nothing."
    end

    result = Wordpress::Importer.new(
      path: path,
      legacy_site_url: KantanPress::Config.legacy_site_url,
      author: User.first
    ).call

    puts
    result[:stats].sort.each do |kind, tallies|
      puts format("  %-12s %s", kind, tallies.sort.map { |k, v| "#{k}=#{v}" }.join("  "))
    end

    if result[:errors].any?
      puts "\n  #{result[:errors].size} error(s):"
      result[:errors].first(20).each { |error| puts "    - #{error}" }
      puts "    ..." if result[:errors].size > 20
    end

    pending = MediaItem.awaiting_fetch.count
    puts "\n  #{pending} image(s) queued for download."
    puts downloads_note.call if pending.positive?
  end

  desc "Re-enqueue every image that has not been stored yet"
  task retry_media: :environment do
    items = MediaItem.awaiting_fetch
    items.find_each { |item| Wordpress::FetchMediaJob.perform_later(item.id) }

    count = items.count
    puts "Re-enqueued #{count} image(s)."
    puts downloads_note.call if count.positive?
  end

  desc "Check every stored image is really in the object store: rake wordpress:verify_media[reset]"
  task :verify_media, [ :reset ] => :environment do |_task, args|
    reset = args[:reset].to_s == "reset"

    puts "Checking #{MediaItem.stored.count} stored image(s) against #{KantanPress::Config.storage_backend}..."
    result = Wordpress::MediaVerifier.call(reset: reset)

    if result.ok?
      puts "  all #{result.checked} present."
      next
    end

    puts "  #{result.missing.size} of #{result.checked} missing from the store:"
    result.missing.first(20).each do |item|
      featured = Post.where(featured_media_item_id: item.id).pluck(:slug)
      note = featured.any? ? "  (featured on #{featured.join(', ')})" : ""
      puts "    #{item.key}#{note}"
    end
    puts "    ..." if result.missing.size > 20

    if reset
      puts "\n  Reset to pending. Run `bin/rails wordpress:retry_media` to re-fetch."
    else
      puts "\n  Re-run as `rake wordpress:verify_media[reset]` to queue them for re-fetching."
    end
  end

  desc "Point links between posts at this site instead of the old domain: rake wordpress:rewrite_links[apply]"
  task :rewrite_links, [ :apply ] => :environment do |_task, args|
    apply = args[:apply].to_s == "apply"
    legacy_site_url = KantanPress::Config.legacy_site_url

    # The import can read the old address out of the export file; this task
    # has no file, so the setting is the only source.
    if legacy_site_url.blank?
      abort "KANTAN_LEGACY_SITE_URL is not set — there is no old site address to look for."
    end

    # The hosts exactly as the rewriter will compare them. A value with no
    # scheme ("techandfi.com") parses to no host at all, and the run would
    # then report every post as clean.
    hosts = Wordpress::ContentRewriter.new(legacy_site_url: legacy_site_url).legacy_hosts
    if hosts.empty?
      abort "KANTAN_LEGACY_SITE_URL must be a full address such as https://techandfi.com, not #{legacy_site_url.inspect}."
    end

    puts "Checking #{Post.count} post(s) for links to #{hosts.join(', ')}..."
    result = Wordpress::LegacyLinkRewriter.call(legacy_site_url: legacy_site_url, apply: apply)

    if result.changed.empty?
      puts "  none link to the old site."
      next
    end

    puts "  #{result.changed.size} of #{result.checked} post(s) link to the old site:"
    result.changed.first(20).each { |post| puts "    #{post.slug}" }
    puts "    ..." if result.changed.size > 20

    if apply
      puts "\n  Rewrote the links in #{result.changed.size} post(s)."
    else
      puts "\n  Re-run as `rake wordpress:rewrite_links[apply]` to rewrite them."
    end
  end

  desc "Report on media fetch progress"
  task media_status: :environment do
    MediaItem.group(:status).count.sort.each { |status, count| puts format("  %-8s %d", status, count) }

    # A failed fetch updates the row, so updated_at is when it last failed.
    failed = MediaItem.failed.order(updated_at: :desc).limit(10)
    if failed.any?
      puts "\n  most recent failures:"
      failed.each { |item| puts "    #{item.key}: #{item.fetch_error}" }
    end
  end
end
