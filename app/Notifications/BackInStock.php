<?php

namespace App\Notifications;

use App\Models\Product;
use App\Models\ProductVariant;
use App\Models\Tenant;
use App\Support\Money;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;

/** E-mail to a shopper: the size / colour they asked about is back in the shop. */
class BackInStock extends Notification
{
    public function __construct(public Product $product, public ProductVariant $variant, public Tenant $house, public string $productUrl,
        public string $stopUrl, public ?string $name = null)
    {
    }

    public function via($notifiable): array
    {
        return ['mail'];
    }

    public function toMail($notifiable): MailMessage
    {
        $what = $this->product->name . ($this->variant->label ? ' (' . $this->variant->label . ')' : '');

        return (new MailMessage)
            ->subject($this->house->name . ': ' . $what . ' is back')
            ->greeting('Hello' . ($this->name ? ' ' . $this->name : '') . ',')
            ->line("Good news — {$what} is back in stock at {$this->house->name}, at " . Money::format((float) $this->variant->price) . '.')
            ->line('We don’t hold it for you, so it may sell out again.')
            ->action('Shop it now', $this->productUrl)
            ->line('You asked us to tell you once; we won’t e-mail you about it again. [Stop alerts from this shop](' . $this->stopUrl . ')')
            ->salutation('— ' . $this->house->name);
    }
}
