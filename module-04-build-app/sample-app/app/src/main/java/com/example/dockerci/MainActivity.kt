package com.example.dockerci

import android.os.Bundle
import androidx.appcompat.app.AppCompatActivity

/**
 * Minimal activity for the Docker CI sample app.
 * This just displays "Hello Docker CI!" to prove the build works.
 */
class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
    }
}
