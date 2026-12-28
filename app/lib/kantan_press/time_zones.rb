module KantanPress
  # The time zones a site can choose from, as WordPress lists them: every city
  # that the server's own time zone data knows, under its part of the world.
  #
  # Not ActiveSupport::TimeZone.all, which has 152 names for the whole world and
  # leaves out Manila, among many others.
  module TimeZones
    REGIONS = %w[Africa America Antarctica Arctic Asia Atlantic Australia Europe Indian Pacific].freeze

    module_function

    # "UTC", "Africa/Abidjan" and so on. The data has other names for the same
    # zones too. Those are left out, above all "Etc/GMT-8", which is UTC+8.
    def names
      [ "UTC", *TZInfo::Timezone.all_identifiers.select { |name| REGIONS.include?(name.split("/").first) } ]
    end

    # "Manila" for "Asia/Manila", and "Buenos Aires, Argentina" for
    # "America/Argentina/Buenos_Aires". The city is first, because typing in a
    # list goes to what starts with those letters.
    def place(name)
      region, *place = name.tr("_", " ").split("/")

      REGIONS.include?(region) ? place.reverse.join(", ") : name
    end
  end
end
