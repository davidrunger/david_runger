class Stores::Save < ApplicationAction
  requires :store, Store
  requires :attributes, ActionController::Parameters

  fails_with :invalid

  def execute
    store.assign_attributes(attributes)
    store.slug = store.name&.parameterize

    if !store.save
      result.invalid!
    end
  end
end
