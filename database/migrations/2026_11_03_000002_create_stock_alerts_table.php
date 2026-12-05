<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Shoppers who asked to be told when a sold-out size / colour is back in the shop. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('stock_alerts', function (Blueprint $table) {
            $table->id();
            $table->foreignId('tenant_id')->constrained()->cascadeOnDelete();
            $table->foreignId('product_id')->constrained('products')->cascadeOnDelete();
            $table->foreignId('product_variant_id')->constrained('product_variants')->cascadeOnDelete();
            $table->foreignId('account_id')->nullable()->constrained('store_accounts')->nullOnDelete();
            $table->string('name', 80)->nullable();
            $table->string('email', 160);
            $table->string('phone', 30)->nullable();
            $table->string('token', 40)->unique();                 // for "stop these e-mails"
            $table->string('status', 20)->default('waiting');      // waiting, sent, cancelled
            $table->timestamp('notified_at')->nullable();
            $table->timestamps();

            $table->unique(['product_variant_id', 'email']);
            $table->index(['tenant_id', 'status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('stock_alerts');
    }
};
