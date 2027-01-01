# frozen_string_literal: true

module Belay
  module Sources
    # Turns the number with which a registry refuses into a sentence for the owner.
    module Refusals
      module_function

      def check(response, address)
        return response if response.ok?
        raise Fail, case response.status
        when 401, 403 then "#{address.title} does not show #{address.name}. Either it does not exist, or it is private and needs a docker login on this server"
        when 404 then "there is no image #{address}"
        when 429 then "#{address.title} answers no more questions for now. Belay asks again later; a docker login on this server raises the limit"
        when 500.. then "#{address.title} has a problem of its own (#{response.status})"
        else "#{address.title} refused the question about #{address.name} (#{response.status})"
        end
      end
    end
  end
end
