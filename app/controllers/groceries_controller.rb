class GroceriesController < ApplicationController
  self.body_classes = %w[flex flex-col h-dvh]
  self.container_classes = %w[flex-1 overflow-auto]

  render_flash_messages_via_js(only: %i[index])

  def index
    authorize(Store)

    @title = 'Groceries'
    @ios_theme_color = '#e0e7ff'

    spouse = current_user.spouse

    # These routes match any slug, so verify that it identifies an accessible store.
    store_slug = request.path_parameters[:slug]
    if store_slug
      store_scope =
        if request.path_parameters[:store_owner] == 'spouse'
          spouse ? spouse.stores.where.not(private: true) : Store.none
        else
          current_user.stores
        end
      store_scope.find_by!(slug: store_slug)
    end

    bootstrap(
      current_user: UserSerializer::Basic.new(current_user),
      spouse: spouse && UserSerializer::Basic.new(spouse),
      own_stores:
        StoreSerializer.new(
          current_user.stores.with_grocery_data,
          params: { current_user: },
        ),
      spouse_stores:
        if spouse
          StoreSerializer.new(
            spouse.stores.where.not(private: true).with_grocery_data,
            params: { current_user: },
          )
        else
          []
        end,
    )
    render :index
  end
end
