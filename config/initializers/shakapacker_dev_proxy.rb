# frozen_string_literal: true

# rack-proxy 2.0 refuses a backend derived from the Host header with a bare 502 unless the
# deployment opts in, and Shakapacker 7.1 inserts its dev-server proxy without that option -- so
# every /entry/* asset answers 502, no client bundle loads, and every React page renders blank
# while the Rails chrome around it paints normally.
#
# Opting in is safe here, where it would not be in general: the guard is against a CLIENT choosing
# the backend, and DevServerProxy#perform_request overwrites HTTP_HOST with the host from
# shakapacker.yml before the backend is derived, so a request cannot point it anywhere.
#
# The option is defaulted on the class rather than swapped into the middleware stack because the
# gem's railtie inserts the proxy after `config/initializers` have run, and a swap recorded earlier
# fails to find it. Only `development` carries a dev_server section, so production and test never
# insert the middleware at all and never reach this.
if Rails.env.development?
  module ShakapackerDevProxyBackend
    def initialize(app = nil, opts = {})
      super(app, opts.merge(allow_dynamic_backend: true))
    end
  end

  Shakapacker::DevServerProxy.prepend(ShakapackerDevProxyBackend)
end
