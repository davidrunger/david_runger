class Rack::Attack
  PATH_FRAGMENT_SEPARATOR_REGEX = %r{/|\.|\?|-|_|=|\d|%}
  PENTESTERS_PREFIX = 'pentesters-'
  PENTESTING_FINDTIME = 1.day.freeze
  PUBLIC_TELEMETRY_REQUEST_LIMIT = 10
  LOG_CSV_UPLOAD_REQUEST_LIMIT = 30
  LOG_CSV_UPLOAD_ENDPOINT = %r{\A/logs/uploads(?:\.[^/]+)?/?\z}
  PUBLIC_TELEMETRY_ENDPOINTS = {
    csp_reports: %r{\A/api/csp_reports(?:\.[^/]+)?/?\z},
    events: %r{\A/api/events(?:\.[^/]+)?/?\z},
  }.freeze
  WHITELISTED_PATH_PREFIXES = %w[
    /assets/blazer/
    /auth/failure?
    /auth/google_oauth2?
    /blazer/
    /flipper/
    /sidekiq/
    /vite-admin/
    /vite/
  ].freeze

  # Limit all IPs to 60 requests per clock minute
  # rubocop:disable-next Style/SymbolProc
  throttle('req/ip', limit: 60, period: 1.minute) do |request|
    request.ip
  end

  PUBLIC_TELEMETRY_ENDPOINTS.each do |endpoint, path_regex|
    throttle("#{endpoint}/ip", limit: PUBLIC_TELEMETRY_REQUEST_LIMIT, period: 1.minute) do |request|
      if request.post? && request.path.match?(path_regex)
        request.ip
      end
    end
  end

  throttle('logs/uploads/global', limit: LOG_CSV_UPLOAD_REQUEST_LIMIT, period: 1.hour) do |request|
    if request.post? && request.path.match?(LOG_CSV_UPLOAD_ENDPOINT)
      'all'
    end
  end

  class << self
    prepend Memoization

    memoize \
    def banned_path_fragments
      # rescue because sometimes the database might not even exist yet, e.g. during tests
      Set.new((BannedPathFragment.pluck(:value) rescue []).map(&:freeze)).freeze
    end

    memoize \
    def blocked_ips
      # rescue because sometimes the database might not even exist yet, e.g. during tests
      Set.new((IpBlock.pluck(:ip) rescue []).map(&:freeze)).freeze
    end

    def blocked_path?(request)
      fullpath = request.fullpath
      if fullpath.include?("\u0000")
        true
      elsif WHITELISTED_PATH_PREFIXES.any? { fullpath.start_with?(it) }
        false
      else
        fragments(fullpath).any? do |fragment|
          fragment.downcase.in?(Rack::Attack.banned_path_fragments)
        end && !valid_route?(request)
      end
    end

    private

    def valid_route?(request)
      route = Rails.application.routes.recognize_path_with_request(
        ActionDispatch::Request.new(request.env),
        request.path,
        {},
        raise_on_missing: false,
      )

      if !route
        false
      elsif route[:controller] == 'blog' && route[:action] == 'assets'
        existing_blog_asset?(request.path)
      else
        true
      end
    end

    def existing_blog_asset?(path)
      relative_path = path.sub(%r{\A/*}, '')
      blog_directory = Rails.root.join('blog').realpath
      absolute_path = Rails.root.join(relative_path).realpath
      absolute_path.file? &&
        absolute_path.to_s.start_with?("#{blog_directory}/") &&
        File.extname(absolute_path).delete_prefix('.').in?(BlogController::SERVABLE_FILE_EXTENSIONS)
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    def fragments(fullpath)
      fullpath.
        split(PATH_FRAGMENT_SEPARATOR_REGEX).
        filter_map(&:presence)
    end
  end
end

Rails.application.reloader.to_prepare do
  # Trigger memoization during bootup (rather than waiting until first request is made).
  # Do it within a `reloader.to_prepare` block to avoid warning about autoloading constants.
  Rack::Attack.banned_path_fragments
  Rack::Attack.blocked_ips
end

# Block IPs requesting Wordpress paths etc.
# After 2 blocked requests in 1 day, block all requests from that IP.
Rack::Attack.blocklist('fail2ban pentesters') do |request|
  # `filter` returns truthy value if request fails the checks or if it's from a previously banned IP
  Rack::Attack::Fail2Ban.filter(
    "#{Rack::Attack::PENTESTERS_PREFIX}#{request.ip}",
    maxretry: 2,
    findtime: Rack::Attack::PENTESTING_FINDTIME,
    bantime: 1.day, # this is just until next dyno restart, when `IpBlock` we create will permaban
  ) do
    is_blocked_path = Rack::Attack.blocked_path?(request)

    if is_blocked_path
      IpBlocks::StoreRequestBlockInRedis.run!(ip: request.ip, path: request.fullpath)
    end

    is_blocked_path
  end
end

Rack::Attack.blocklist('blocked IPs') do |request|
  request.ip.in?(Rack::Attack.blocked_ips)
end

# https://github.com/rack/rack-attack#logging--instrumentation
ActiveSupport::Notifications.
  subscribe(/rack_attack/) do |name, _start, _finish, _request_id, payload|
    if payload.keys == [:discriminator] # from InstrumentFail2BanEventMonkeypatch
      next
    end

    request = payload[:request]
    match_data = request.env.fetch('rack.attack.match_data', {})
    Rails.logger.info(<<~LOG.squish)
      [rack-attack]
      event=#{name}
      matched=#{request.env['rack.attack.matched']}
      match_count=#{match_data[:count]}
      match_limit=#{match_data[:limit]}
      ip=#{request.ip}
      fullpath=#{request.fullpath}
      request_method=#{request.request_method}
      user_agent=#{request.user_agent}
    LOG
  end

# this notification gets triggered via `InstrumentFail2BanEvent` monkeypatch
ActiveSupport::Notifications.subscribe(
  'fail2banned.rack_attack',
) do |_name, _start, _finish, _request_id, payload|
  ip = payload[:discriminator].sub(Rack::Attack::PENTESTERS_PREFIX, '')
  # do this asynchronously so that all blocked request data will be registered in Redis first
  CreateIpBlock.perform_in(5.seconds, ip)
end
