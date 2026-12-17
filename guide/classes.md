# Classes and interfaces

Objects are **copied** between Pascal and JavaScript. Changing the copy on one side does not change the other side.

```pascal
type
  TItem = class
  private
    FName: string;
    FPrice: Currency;
  public
    property Name: string read FName write FName;
    property Price: Currency read FPrice write FPrice;
  end;

  TOrder = class
  private
    FItems: TObjectList<TItem>;
    function GetTotal: Currency;
  public
    constructor Create;
    destructor Destroy; override;
    property Items: TObjectList<TItem> read FItems;
    property Total: Currency read GetTotal;
  end;

[JSExport]
function Discount(Order: TOrder; Percent: Integer): TOrder;
```

```js
const item = new wasm.models.TItem();
item.Name = 'Pen';
item.Price = 10;

const order = new wasm.models.TOrder();   // values come from the Pascal constructor
order.Items.push(item);

const result = wasm.methods.Discount(order, 20);
console.log(result.Total, result.Items[0].Name);
```

## What is copied

- Public and published properties and fields. Getters and setters run.
- Lists (`TList<T>`, `TObjectList<T>`, `TStringList`) become arrays.
- Objects that point to each other keep the same relation in the copy.
- `nil` is `null`.

Not copied:

- indexed properties and `class` properties
- properties whose type cannot be converted, such as events; the compiler shows warning DW104
- extra properties of a descendant: the declared type decides what is copied

## Passing objects to Pascal

- The class needs a constructor `Create` without parameters.
- For an interface parameter, exactly one class that implements it must be found.
- An inner object or list that the constructor created is filled, not replaced.

Otherwise the compiler reports an error.

## Who frees the objects

By default you free nothing that was created for the call:

- Objects passed as parameters are freed when the call ends.
- The returned object is freed if it was created during the call. This includes the objects in a returned array or list.
- Objects that existed before the call are not touched.

If Pascal keeps an object after the call, say so with `Wasm.Objects.Keep`:

```pascal
var
  Orders: TObjectList<TOrder>;

[JSExport(Wasm.Objects.Keep)]
procedure AddOrder(Order: TOrder);
begin
  Orders.Add(Order);
end;
```

Then nothing is freed automatically, and your code must free the object.

An object returned by a `[JSImport]` function belongs to Pascal; free it yourself.
